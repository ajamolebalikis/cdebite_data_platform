import json
import logging
import os
import urllib.request
from datetime import datetime, timedelta, timezone

from airflow import DAG
from airflow.providers.standard.operators.bash import BashOperator

PROJECT_DIR = "/opt/airflow/project"
GOOGLE_CREDENTIALS = f"{PROJECT_DIR}/secrets/google-service-account.json"


def notify_failure(context) -> None:
    """Log every failed task, and post to Slack if ALERT_WEBHOOK_URL is set."""
    task = context["task_instance"]
    message = f"CDEBite pipeline failed: task={task.task_id}, run={task.run_id}"
    logging.error(message)

    webhook = os.getenv("ALERT_WEBHOOK_URL")
    if webhook:
        request = urllib.request.Request(
            webhook,
            data=json.dumps({"text": message}).encode(),
            headers={"Content-Type": "application/json"},
        )
        urllib.request.urlopen(request, timeout=10)


default_args = {
    "owner": "cdebite",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "on_failure_callback": notify_failure,
}

with DAG(
    dag_id="cdebite_data_platform",
    description="Extract CDEBite sources, land them in S3, load Redshift and run dbt.",
    default_args=default_args,
    start_date=datetime(2026, 12, 15, tzinfo=timezone.utc),
    schedule="@daily",
    catchup=False,
    max_active_runs=1,
    tags=["cdebite", "ingestion", "dbt"],
) as dag:

    def script(task_id: str, **kwargs) -> BashOperator:
        return BashOperator(
            task_id=task_id,
            bash_command=f"python src/cdebite_pipeline/{task_id}.py",
            cwd=PROJECT_DIR,
            **kwargs,
        )

    extracts = [
        script("extract_postgres"),
        script("extract_s3"),
        script(
            "extract_google_sheets",
            env={"GOOGLE_APPLICATION_CREDENTIALS": GOOGLE_CREDENTIALS},
            append_env=True,
        ),
    ]

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=(
            f"dbt build --project-dir {PROJECT_DIR}/cdebite_warehouse "
            "--profiles-dir /home/airflow/.dbt --target redshift"
        ),
        cwd=PROJECT_DIR,
    )

    extracts >> script("upload_raw_to_s3") >> script("load_redshift") >> dbt_build
