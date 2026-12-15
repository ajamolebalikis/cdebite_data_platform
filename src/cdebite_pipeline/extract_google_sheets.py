import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

import gspread
import pyarrow as pa
import pyarrow.parquet as pq
from dotenv import load_dotenv


PROJECT_ROOT = Path(__file__).resolve().parents[2]
OUTPUT_ROOT = PROJECT_ROOT / "data" / "raw" / "google_sheets"

TRACKERS = {
    "courier_shifts_incentives": "GOOGLE_SHEET_1_ID",
    "marketing_campaigns_promos": "GOOGLE_SHEET_2_ID",
    "restaurant_commission_contracts": "GOOGLE_SHEET_3_ID",
    "support_refunds_disputes": "GOOGLE_SHEET_4_ID",
}


def safe_name(value: str) -> str:
    name = re.sub(r"[^A-Za-z0-9._-]+", "_", value).strip("_")
    return name or "worksheet"


def make_unique_headers(raw_headers: list[str], width: int) -> list[str]:
    original = raw_headers + [
        f"extra_column_{i:03d}"
        for i in range(1, width - len(raw_headers) + 1)
    ]

    result = []
    seen = set()

    for index, header in enumerate(original, start=1):
        base = header if header else f"column_{index:03d}"
        candidate = base
        suffix = 2

        while candidate in seen:
            candidate = f"{base}__{suffix}"
            suffix += 1

        result.append(candidate)
        seen.add(candidate)

    return result


def extract_sheets() -> None:
    load_dotenv(PROJECT_ROOT / ".env")

    credentials_file = Path(
        os.environ["GOOGLE_APPLICATION_CREDENTIALS"]
    ).expanduser()
    if not credentials_file.is_absolute():
        credentials_file = PROJECT_ROOT / credentials_file

    client = gspread.service_account(filename=str(credentials_file))
    manifest = []

    for tracker_name, id_variable in TRACKERS.items():
        spreadsheet_id = os.environ[id_variable]
        spreadsheet = client.open_by_key(spreadsheet_id)

        for worksheet in spreadsheet.worksheets():
            values = worksheet.get_all_values()
            if not values:
                print(f"{tracker_name}/{worksheet.title}: empty worksheet")
                continue

            raw_headers = values[0]
            data_rows = values[1:]
            width = max(
                len(raw_headers),
                max((len(row) for row in data_rows), default=0),
            )
            headers = make_unique_headers(raw_headers, width)
            extracted_at = datetime.now(timezone.utc)
            records = []

            for row_number, row in enumerate(data_rows, start=2):
                if not any(cell != "" for cell in row):
                    continue

                padded_row = row + [""] * (width - len(row))
                record = dict(zip(headers, padded_row, strict=True))
                record["_source_row_number"] = row_number
                record["_source_worksheet"] = worksheet.title
                record["_extracted_at_utc"] = extracted_at
                records.append(record)

            output_dir = OUTPUT_ROOT / tracker_name
            output_dir.mkdir(parents=True, exist_ok=True)
            output_path = output_dir / f"{safe_name(worksheet.title)}.parquet"

            if records:
                table = pa.Table.from_pylist(records)
            else:
                table = pa.table(
                    {
                        header: pa.array([], type=pa.string())
                        for header in headers
                    }
                )

            pq.write_table(table, output_path, compression="snappy")
            print(
                f"{tracker_name}/{worksheet.title}: "
                f"wrote {len(records)} rows"
            )

            manifest.append(
                {
                    "tracker": tracker_name,
                    "spreadsheet_id": spreadsheet_id,
                    "worksheet": worksheet.title,
                    "raw_headers": raw_headers,
                    "row_count": len(records),
                    "extracted_at_utc": extracted_at.isoformat(),
                }
            )

    manifest_path = OUTPUT_ROOT / "manifest.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(
        json.dumps(manifest, indent=2),
        encoding="utf-8",
    )


if __name__ == "__main__":
    extract_sheets()