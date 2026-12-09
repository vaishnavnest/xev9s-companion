"""
XEV 9S Background Report Worker Entrypoint.

Supports two deployment modes via WORKER_MODE:
- aws (default): Polls Amazon SQS (LocalStack), generates PDF/CSV, uploads to S3.
- local (K8s): Zero-AWS mode; polls MongoDB for 'requested' jobs and writes to LOCAL_REPORTS_DIR.
"""

import json
import logging
import os
import signal
import threading
from datetime import UTC, datetime, timedelta
from typing import Any

from botocore.exceptions import BotoCoreError, ClientError
from pymongo import MongoClient, ReturnDocument
from pymongo.errors import PyMongoError

from logging_config import configure_worker_logging
from metrics import observe_report_job, start_worker_metrics_server
from processor import process_report_job

configure_worker_logging()
logger = logging.getLogger("report-worker")

WORKER_MODE = os.getenv("WORKER_MODE", "aws").lower().strip()
LOCAL_REPORTS_DIR = os.getenv("LOCAL_REPORTS_DIR", "/data/reports")
AWS_ENDPOINT_URL = os.getenv("AWS_ENDPOINT_URL", "http://localstack:4566")
AWS_REGION = os.getenv("AWS_REGION", "us-east-1")
REPORT_QUEUE_URL = os.getenv("REPORT_QUEUE_URL", "http://localstack:4566/000000000000/xev9s-report-queue")
REPORT_BUCKET_NAME = os.getenv("REPORT_BUCKET_NAME", "xev9s-reports")
MONGODB_URI = os.getenv("MONGODB_URI", "mongodb://mongodb:27017")
MONGODB_DATABASE = os.getenv("MONGODB_DATABASE", "Xev9s_db")
POLL_INTERVAL = int(os.getenv("POLL_INTERVAL", "5"))
STALE_PROCESSING_SECONDS = int(os.getenv("STALE_PROCESSING_SECONDS", "120"))
LOCAL_MAX_RETRIES = int(os.getenv("LOCAL_MAX_RETRIES", "3"))
LOCAL_RETRY_BASE_SECONDS = int(os.getenv("LOCAL_RETRY_BASE_SECONDS", "5"))

running = True
_stop_event = threading.Event()
_NON_RETRYABLE_ERRORS = (ValueError, KeyError, TypeError)
_JOB_ERRORS = (
    json.JSONDecodeError, ValueError, KeyError, TypeError, LookupError,
    ArithmeticError, OSError, RuntimeError, BotoCoreError, ClientError, PyMongoError,
)


def handle_shutdown(signum: int, _frame: Any) -> None:
    """Graceful shutdown signal handler."""
    global running
    sig_name = signal.Signals(signum).name
    logger.info("Received %s. Stopping report worker...", sig_name)
    running = False
    _stop_event.set()


def create_aws_clients() -> tuple[Any, Any]:
    """Create boto3 SQS and S3 clients configured for LocalStack (imported only in aws mode)."""
    import boto3

    aws_kwargs = {
        "region_name": AWS_REGION,
        "endpoint_url": AWS_ENDPOINT_URL,
        "aws_access_key_id": os.getenv("AWS_ACCESS_KEY_ID", "test"),  # gitleaks:allow
        "aws_secret_access_key": os.getenv("AWS_SECRET_ACCESS_KEY", "test"),  # gitleaks:allow
    }
    return boto3.client("sqs", **aws_kwargs), boto3.client("s3", **aws_kwargs)


def poll_once(sqs_client: Any, s3_client: Any, database: Any) -> int:
    """Receive and process up to 5 SQS messages. Returns processed count."""
    response = sqs_client.receive_message(
        QueueUrl=REPORT_QUEUE_URL, MaxNumberOfMessages=5, WaitTimeSeconds=10
    )
    messages = response.get("Messages", [])
    processed = 0

    for message in messages:
        receipt_handle = message["ReceiptHandle"]
        try:
            payload = json.loads(message["Body"])
            observe_report_job(
                payload,
                lambda p=payload: process_report_job(p, database, s3_client=s3_client, bucket_name=REPORT_BUCKET_NAME),
            )
            sqs_client.delete_message(QueueUrl=REPORT_QUEUE_URL, ReceiptHandle=receipt_handle)
            processed += 1
        except _JOB_ERRORS as exc:
            logger.warning(
                "Message %s left in queue for retry/DLQ due to error: %s",
                message.get("MessageId"), exc,
            )
    return processed


def _schedule_local_retry(database: Any, job: dict[str, Any], exc: Exception) -> None:
    """Re-queue a transient local job failure with exponential backoff up to LOCAL_MAX_RETRIES."""
    report_id = job.get("report_id")
    attempts = max(1, int(job.get("attempt_count") or 0))
    if not report_id or attempts >= LOCAL_MAX_RETRIES:
        return
    delay = LOCAL_RETRY_BASE_SECONDS * (2 ** (attempts - 1))
    now = datetime.now(UTC)
    database["reports"].update_one(
        {"report_id": report_id},
        {"$set": {
            "status": "requested",
            "attempt_count": attempts,
            "next_retry_at": now + timedelta(seconds=delay),
            "failure_reason": str(exc),
            "updated_at": now,
        }},
    )


def poll_local_once(database: Any, local_dir: str = LOCAL_REPORTS_DIR) -> int:
    """Claim ready or stale 'processing' MongoDB jobs in zero-AWS local PV mode."""
    now = datetime.now(UTC)
    stale_cutoff = now - timedelta(seconds=STALE_PROCESSING_SECONDS)
    database["reports"].update_many(
        {"status": "processing", "updated_at": {"$lte": stale_cutoff}, "attempt_count": {"$gte": LOCAL_MAX_RETRIES}},
        {"$set": {"status": "failed", "failure_reason": "Worker exceeded maximum recovery attempts", "updated_at": now}},
    )

    processed = 0
    for _ in range(5):
        now = datetime.now(UTC)
        stale_cutoff = now - timedelta(seconds=STALE_PROCESSING_SECONDS)
        job = database["reports"].find_one_and_update(
            {"$or": [
                {"status": "requested", "$or": [
                    {"next_retry_at": {"$exists": False}},
                    {"next_retry_at": None},
                    {"next_retry_at": {"$lte": now}},
                ]},
                {"status": "processing", "updated_at": {"$lte": stale_cutoff}, "$or": [
                    {"attempt_count": {"$exists": False}},
                    {"attempt_count": {"$lt": LOCAL_MAX_RETRIES}},
                ]},
            ]},
            {"$set": {"status": "processing", "updated_at": now}, "$inc": {"attempt_count": 1}},
            sort=[("requested_at", 1)],
            return_document=ReturnDocument.AFTER,
        )
        if job is None:
            break
        try:
            observe_report_job(job, lambda j=job: process_report_job(j, database, local_dir=local_dir))
            processed += 1
        except _NON_RETRYABLE_ERRORS as exc:
            logger.warning("Local report job %s failed permanently: %s", job.get("report_id"), exc)
        except (OSError, PyMongoError, RuntimeError, ArithmeticError, LookupError) as exc:
            logger.warning("Local report job %s failed (transient): %s", job.get("report_id"), exc)
            _schedule_local_retry(database, job, exc)
    return processed


def main() -> None:
    """Initialize clients and run the polling loop for the configured WORKER_MODE."""
    if WORKER_MODE not in {"aws", "local"}:
        raise ValueError(f"Unsupported WORKER_MODE: {WORKER_MODE}")

    _stop_event.clear()
    signal.signal(signal.SIGINT, handle_shutdown)
    signal.signal(signal.SIGTERM, handle_shutdown)
    start_worker_metrics_server()
    logger.info("Starting XEV 9S Report Worker (mode=%s)", WORKER_MODE)

    mongo_client = MongoClient(MONGODB_URI, serverSelectionTimeoutMS=5000, tz_aware=True)
    sqs_client = None
    s3_client = None
    try:
        database = mongo_client[MONGODB_DATABASE]
        if WORKER_MODE == "aws":
            sqs_client, s3_client = create_aws_clients()
        while running:
            try:
                if WORKER_MODE == "local":
                    if poll_local_once(database, LOCAL_REPORTS_DIR) == 0:
                        _stop_event.wait(POLL_INTERVAL)
                else:
                    poll_once(sqs_client, s3_client, database)
            except (PyMongoError, OSError):
                logger.exception("Worker storage/database error")
                _stop_event.wait(POLL_INTERVAL)
            except _JOB_ERRORS as exc:
                logger.warning("Worker poll error (retrying in %ss): %s", POLL_INTERVAL, exc)
                _stop_event.wait(POLL_INTERVAL)
    finally:
        for client in (sqs_client, s3_client, mongo_client):
            if client is not None and hasattr(client, "close"):
                client.close()
        logger.info("XEV 9S Report Worker stopped cleanly.")


if __name__ == "__main__":
    main()
