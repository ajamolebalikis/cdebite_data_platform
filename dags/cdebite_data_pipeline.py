from datetime import datetime, timedelta, timezone

from airflow import DAG
from airflow.operators.bash import BashOperator


PROJECT_DIR = "/opt/airflow/project"
GOOGLE_CREDENTIALS = (
    f"{PROJECT_DIR}/secrets/google-service-account.json"
)

default_args = {
    "owner": "cdebite",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
}

with DAG(
    dag_id="cdebite_data_platform",
    description="Extract CDEBite sources to local raw storage, then build dbt models.",
    default_args=default_args,
    start_date=datetime(2026, 12, 15, tzinfo=timezone.utc),
    schedule=None,
    catchup=False,
    max_active_runs=1,
    tags=["cdebite", "ingestion", "dbt"],
) as dag:

    extract_postgres = BashOperator(
        task_id="extract_postgres",
        bash_command="python src/cdebite_pipeline/extract_postgres.py",
        cwd=PROJECT_DIR,
    )

    extract_s3 = BashOperator(
        task_id="extract_s3",
        bash_command="python src/cdebite_pipeline/extract_s3.py",
        cwd=PROJECT_DIR,
    )

    upload_raw_to_s3 = BashOperator(
    task_id="upload_raw_to_s3",
    bash_command="python src/cdebite_pipeline/upload_raw_to_s3.py",
    cwd=PROJECT_DIR,
    )

    extract_google_sheets = BashOperator(
        task_id="extract_google_sheets",
        bash_command="python src/cdebite_pipeline/extract_google_sheets.py",
        cwd=PROJECT_DIR,
        env={
            "GOOGLE_APPLICATION_CREDENTIALS": GOOGLE_CREDENTIALS,
        },
        append_env=True,
    )

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=(
            "dbt build "
            "--project-dir /opt/airflow/project/cdebite_warehouse "
            "--profiles-dir /home/airflow/.dbt"
        ),
        cwd=PROJECT_DIR,
        env={
            "DBT_PROFILES_DIR": "/home/airflow/.dbt",
        },
        append_env=True,
    )

    [
        extract_postgres,
        extract_s3,
        extract_google_sheets,
        upload_raw_to_s3,
    ] >> dbt_build