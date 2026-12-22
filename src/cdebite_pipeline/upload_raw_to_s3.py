import hashlib
import os
from pathlib import Path

import boto3
from botocore.exceptions import ClientError
from dotenv import load_dotenv


PROJECT_ROOT = Path(__file__).resolve().parents[2]
RAW_ROOT = PROJECT_ROOT / "data" / "raw"


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def existing_sha256(s3, bucket: str, key: str) -> str | None:
    try:
        response = s3.head_object(Bucket=bucket, Key=key)
    except ClientError as error:
        code = error.response.get("Error", {}).get("Code")
        if code in {"404", "NoSuchKey", "NotFound"}:
            return None
        raise

    return response.get("Metadata", {}).get("sha256")


def upload_raw_files() -> None:
    load_dotenv(PROJECT_ROOT / ".env")

    bucket = os.environ.get("S3_RAW_BUCKET", "").strip()
    if not bucket:
        raise RuntimeError("Set S3_RAW_BUCKET in the local .env file.")

    prefix = os.getenv("S3_RAW_PREFIX", "raw").strip("/")
    profile = os.getenv("S3_RAW_PROFILE", "personal")
    region = os.getenv("AWS_REGION", "eu-central-1")
    expected_account = os.getenv("AWS_EXPECTED_ACCOUNT_ID", "054799275049")

    session = boto3.Session(profile_name=profile, region_name=region)
    actual_account = session.client("sts").get_caller_identity()["Account"]
    if actual_account != expected_account:
        raise RuntimeError(
            f"Profile {profile!r} resolved to account {actual_account}; "
            f"expected {expected_account}."
        )

    if not RAW_ROOT.is_dir():
        raise FileNotFoundError(f"Raw data folder does not exist: {RAW_ROOT}")

    s3 = session.client("s3")
    uploaded = 0
    skipped = 0

    for path in sorted(RAW_ROOT.rglob("*")):
        if not path.is_file():
            continue

        relative_path = path.relative_to(RAW_ROOT).as_posix()
        key = f"{prefix}/{relative_path}" if prefix else relative_path
        checksum = file_sha256(path)

        if existing_sha256(s3, bucket, key) == checksum:
            skipped += 1
            print(f"Unchanged, skipped: s3://{bucket}/{key}")
            continue

        s3.upload_file(
            str(path),
            bucket,
            key,
            ExtraArgs={"Metadata": {"sha256": checksum}},
        )
        uploaded += 1
        print(f"Uploaded: s3://{bucket}/{key}")

    print(f"Upload complete: {uploaded} uploaded, {skipped} unchanged.")


if __name__ == "__main__":
    upload_raw_files()
