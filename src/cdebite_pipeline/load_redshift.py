"""Stage local raw Parquet in S3 and reload the Redshift raw schema."""

import io
import json
import os
from pathlib import Path

import boto3
import pyarrow as pa
import pyarrow.parquet as pq
import redshift_connector
from dotenv import load_dotenv

PROJECT_ROOT = Path(__file__).resolve().parents[2]
RAW = PROJECT_ROOT / "data" / "raw"


def table_files() -> dict[str, list[Path]]:
    tables: dict[str, list[Path]] = {}
    for path in sorted(RAW.rglob("*.parquet")):
        parts = path.relative_to(RAW).parts
        # postgres/<schema>/<table>/, s3/cdebite/<table>/..., google_sheets/<table>/
        name = parts[1] if parts[0] == "google_sheets" else parts[2]
        tables.setdefault(name, []).append(path)
    return tables


def read(path: Path) -> pa.Table:
    table = pq.ParquetFile(path).read()
    for part in path.parts:
        key, _, value = part.partition("=")
        if key in ("year", "month", "day") and key not in table.column_names:
            table = table.append_column(key, pa.array([int(value)] * len(table)))
    for index, field in enumerate(table.schema):
        column = table.column(index)
        if pa.types.is_nested(field.type):
            text = [None if v is None else json.dumps(v, default=str) for v in column.to_pylist()]
            table = table.set_column(index, field.name, pa.array(text, pa.string()))
        elif pa.types.is_dictionary(field.type):
            table = table.set_column(index, field.name, column.cast(field.type.value_type))
        elif pa.types.is_timestamp(field.type):
            table = table.set_column(index, field.name, column.cast(pa.timestamp("us"), safe=False))
    return table.replace_schema_metadata()


def redshift_type(kind: pa.DataType) -> str:
    if pa.types.is_boolean(kind):
        return "BOOLEAN"
    if pa.types.is_integer(kind):
        return "BIGINT"
    if pa.types.is_floating(kind):
        return "DOUBLE PRECISION"
    if pa.types.is_decimal(kind):
        return f"DECIMAL({kind.precision},{kind.scale})"
    if pa.types.is_date(kind):
        return "DATE"
    if pa.types.is_timestamp(kind):
        return "TIMESTAMP"
    return "VARCHAR(65535)"


def conform(table: pa.Table, schema: pa.Schema) -> pa.Table:
    """COPY matches Parquet columns by position, so every file must look the same."""
    columns = [
        table.column(f.name).cast(f.type) if f.name in table.column_names
        else pa.nulls(len(table), f.type)
        for f in schema
    ]
    return pa.table(columns, schema=schema)


def unified_schema(files: list[Path]) -> pa.Schema:
    schema = pa.unify_schemas([read(p).schema for p in files], promote_options="permissive")
    # Redshift has no null type; use text for columns that are always empty.
    return pa.schema(
        [f.with_type(pa.string()) if pa.types.is_null(f.type) else f for f in schema]
    )


def load() -> None:
    load_dotenv(PROJECT_ROOT / ".env")
    bucket = os.environ["S3_RAW_BUCKET"]
    role = os.environ["REDSHIFT_ROLE_ARN"]
    region = os.getenv("AWS_REGION", "eu-central-1")
    s3 = boto3.Session(profile_name=os.environ["REDSHIFT_AWS_PROFILE"]).client("s3")

    tables = table_files()
    if not tables:
        raise RuntimeError(f"No Parquet files under {RAW}")

    connection = redshift_connector.connect(
        host=os.environ["REDSHIFT_HOST"],
        database=os.getenv("REDSHIFT_DATABASE", "cdebite"),
        user=os.environ["REDSHIFT_USER"],
        password=os.environ["REDSHIFT_PASSWORD"],
    )
    cursor = connection.cursor()
    cursor.execute("CREATE SCHEMA IF NOT EXISTS raw_data")
    connection.commit()

    for name, files in tables.items():
        schema = unified_schema(files)
        prefix = f"redshift_stage/{name}/"

        # Clear the previous stage so reruns never load stale files.
        for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefix):
            for item in page.get("Contents", []):
                s3.delete_object(Bucket=bucket, Key=item["Key"])

        for number, path in enumerate(files):
            buffer = io.BytesIO()
            pq.write_table(conform(read(path), schema), buffer)
            s3.put_object(Bucket=bucket, Key=f"{prefix}{number:05d}.parquet", Body=buffer.getvalue())

        columns = ", ".join(f'"{f.name.lower()}" {redshift_type(f.type)}' for f in schema)
        # One transaction: a failed COPY keeps the old table.
        # CASCADE also drops dependent dbt views; the next dbt build recreates them.
        cursor.execute(f'DROP TABLE IF EXISTS raw_data."{name}" CASCADE')
        cursor.execute(f'CREATE TABLE raw_data."{name}" ({columns})')
        cursor.execute(
            f"COPY raw_data.\"{name}\" FROM 's3://{bucket}/{prefix}' "
            f"IAM_ROLE '{role}' FORMAT AS PARQUET REGION '{region}'"
        )
        connection.commit()
        print(f"raw_data.{name}: loaded {len(files)} file(s)")

    connection.close()


if __name__ == "__main__":
    load()
