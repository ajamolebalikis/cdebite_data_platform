import json
import os
from datetime import datetime, timezone
from pathlib import Path

import boto3
from dotenv import load_dotenv


PROJECT_ROOT = Path(__file__).resolve().parents[2]
OUTPUT_ROOT = PROJECT_ROOT / "data" / "raw" / "s3"
SOURCE_PREFIX = "cdebite/"


def extract_s3_objects() -> None:
    load_dotenv(PROJECT_ROOT / ".env")

    bucket = os.environ["S3_SOURCE_BUCKET"]
    region = os.getenv("AWS_REGION", "eu-central-1")

    # The default profile is the CDE source account used to read source S3.
    session = boto3.Session(profile_name="default", region_name=region)
    s3 = session.client("s3")
    paginator = s3.get_paginator("list_objects_v2")

    manifest = []
    downloaded_bytes = 0

    for page in paginator.paginate(Bucket=bucket, Prefix=SOURCE_PREFIX):
        for item in page.get("Contents", []):
            key = item["Key"]
            if not key.endswith(".parquet"):
                continue

            output_path = OUTPUT_ROOT / key
            output_path.parent.mkdir(parents=True, exist_ok=True)
            s3.download_file(bucket, key, str(output_path))

            size = item["Size"]
            downloaded_bytes += size
            manifest.append(
                {
                    "source_bucket": bucket,
                    "source_key": key,
                    "size_bytes": size,
                    "etag": item["ETag"].strip('"'),
                    "last_modified": item["LastModified"].isoformat(),
                    "downloaded_at_utc": datetime.now(timezone.utc).isoformat(),
                }
            )

    if not manifest:
        raise RuntimeError(f"No Parquet objects found under {SOURCE_PREFIX}")

    manifest_path = OUTPUT_ROOT / "manifest.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    print(
        f"Downloaded {len(manifest)} Parquet objects "
        f"({downloaded_bytes:,} bytes) to data/raw/s3"
    )


if __name__ == "__main__":
    extract_s3_objects()