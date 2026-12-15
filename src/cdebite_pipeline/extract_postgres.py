import json
import os
from datetime import datetime, timezone
from pathlib import Path
from uuid import UUID

import boto3
import pyarrow as pa
import pyarrow.parquet as pq
import psycopg
from dotenv import load_dotenv


PROJECT_ROOT = Path(__file__).resolve().parents[2]
SCHEMA = "cde_capstone_project"
TABLES = (
    "couriers",
    "order_items",
    "orders",
    "payments",
    "restaurants",
    "users",
)


def get_database_credentials() -> dict:
    load_dotenv(PROJECT_ROOT / ".env")

    parameter_name = os.environ["SUPABASE_SECRET_PARAMETER"]
    aws_region = os.getenv("AWS_REGION", "eu-central-1")
    aws_profile = os.getenv("AWS_PROFILE", "default")

    session = boto3.Session(
        profile_name=aws_profile,
        region_name=aws_region,
    )
    response = session.client("ssm").get_parameter(
        Name=parameter_name,
        WithDecryption=True,
    )
    credentials = json.loads(response["Parameter"]["Value"])

    required = ("username", "password", "host", "database_name")
    missing = [key for key in required if not credentials.get(key)]
    if missing:
        raise ValueError(
            "The SSM database secret is missing required fields: "
            + ", ".join(missing)
        )

    return credentials


def extract_tables() -> None:
    credentials = get_database_credentials()

    with psycopg.connect(
        host=credentials["host"],
        port=int(credentials.get("port") or 5432),
        dbname=credentials["database_name"],
        user=credentials["username"],
        password=credentials["password"],
        sslmode="require",
        connect_timeout=20,
    ) as connection:
        for table_name in TABLES:
            with connection.cursor() as cursor:
                cursor.execute(
                    f'SELECT * FROM "{SCHEMA}"."{table_name}"'
                )
                column_names = [column.name for column in cursor.description]
                rows = cursor.fetchall()

            extracted_at = datetime.now(timezone.utc)
            records = []

            for row in rows:
                record = dict(zip(column_names, row, strict=True))
                for column, value in record.items():
                    if isinstance(value, UUID):
                        record[column] = str(value)

                record["_source_schema"] = SCHEMA
                record["_source_table"] = table_name
                record["_extracted_at_utc"] = extracted_at
                records.append(record)

            output_dir = (
                PROJECT_ROOT
                / "data"
                / "raw"
                / "postgres"
                / SCHEMA
                / table_name
            )
            output_dir.mkdir(parents=True, exist_ok=True)
            output_path = output_dir / "data.parquet"

            arrow_table = pa.Table.from_pylist(records)
            pq.write_table(arrow_table, output_path, compression="snappy")
            print(f"{SCHEMA}.{table_name}: wrote {len(rows)} rows")


if __name__ == "__main__":
    extract_tables()