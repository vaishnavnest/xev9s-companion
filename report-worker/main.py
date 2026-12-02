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
import time
from datetime import UTC, datetime
from typing import Any

from botocore.exceptions import BotoCoreError, ClientError
from pymongo import MongoClient, ReturnDocument
from pymongo.errors import PyMongoError

from processor import process_report_job

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] [report-worker] %(message)s",
)
logger = logging.getLogger("report-worker")

WORKER_MODE = os.getenv("WORKER_MODE", "aws").lower().strip()
LOCAL_REPORTS_DIR = os.getenv("LOCAL_REPORTS_DIR", "/data/reports")
AWS_ENDPOINT_URL = os.getenv("AWS_ENDPOINT_URL", "http://localstack:4566")
AWS_REGION = os.getenv("AWS_REGION", "us-east-1")
REPORT_QUEUE_URL = os.getenv(
    "REPORT_QUEUE_URL",
    "http://localstack:4566/000000000000/xev9s-report-queue",
)
REPORT_BUCKET_NAME = os.getenv("REPORT_BUCKET_NAME", "xev9s-reports")
MONGODB_URI = os.getenv("MONGODB_URI", "mongodb://mongodb:27017")
MONGODB_DATABASE = os.getenv("MONGODB_DATABASE", "Xev9s_db")
POLL_INTERVAL = int(os.getenv("POLL_INTERVAL", "5"))

running = True


def handle_shutdown(signum: int, _frame: Any) -> None:
    """Graceful shutdown signal handler."""
    global running
    sig_name = signal.Signals(signum).name
    logger.info("Received %s. Stopping report worker...", sig_name)
    running = False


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
        QueueUrl=REPORT_QUEUE_URL,
        MaxNumberOfMessages=5,
        WaitTimeSeconds=10,
    )
    messages = response.get("Messages", [])
    processed = 0

    for message in messages:
        receipt_handle = message["ReceiptHandle"]
        try:
            payload = json.loads(message["Body"])
            process_report_job(payload, database, s3_client=s3_client, bucket_name=REPORT_BUCKET_NAME)
            sqs_client.delete_message(QueueUrl=REPORT_QUEUE_URL, ReceiptHandle=receipt_handle)
            processed += 1
        except (json.JSONDecodeError, ValueError, KeyError, BotoCoreError, ClientError, PyMongoError) as exc:
            logger.warning(
                "Message %s left in queue for retry/DLQ due to error: %s",
                message.get("MessageId"),
                exc,
            )

    return processed


def poll_local_once(database: Any, local_dir: str = LOCAL_REPORTS_DIR) -> int:
    """Claim and process up to 5 'requested' MongoDB jobs in zero-AWS local PV mode."""
    processed = 0
    for _ in range(5):
        job = database["reports"].find_one_and_update(
            {"status": "requested"},
            {"$set": {"status": "processing", "updated_at": datetime.now(UTC)}},
            sort=[("requested_at", 1)],
            return_document=ReturnDocument.AFTER,
        )
        if job is None:
            break
        try:
            process_report_job(job, database, local_dir=local_dir)
            processed += 1
        except (ValueError, KeyError, OSError, PyMongoError) as exc:
            logger.warning("Local report job %s failed: %s", job.get("report_id"), exc)
    return processed


def main() -> None:
    """Initialize clients and run the polling loop for the configured WORKER_MODE."""
    signal.signal(signal.SIGINT, handle_shutdown)
    signal.signal(signal.SIGTERM, handle_shutdown)

    logger.info("Starting XEV 9S Report Worker (mode=%s)", WORKER_MODE)
    mongo_client = MongoClient(MONGODB_URI)
    database = mongo_client[MONGODB_DATABASE]
    sqs_client, s3_client = (None, None) if WORKER_MODE == "local" else create_aws_clients()

    try:
        while running:
            try:
                if WORKER_MODE == "local":
                    count = poll_local_once(database, LOCAL_REPORTS_DIR)
                    if count == 0:
                        time.sleep(POLL_INTERVAL)
                else:
                    poll_once(sqs_client, s3_client, database)
            except (PyMongoError, OSError):
                logger.exception("Worker storage/database error")
                time.sleep(POLL_INTERVAL)
            except (BotoCoreError, ClientError, ValueError, KeyError) as exc:
                logger.warning("Worker poll error (retrying in %ss): %s", POLL_INTERVAL, exc)
                time.sleep(POLL_INTERVAL)
    finally:
        mongo_client.close()
        logger.info("XEV 9S Report Worker stopped cleanly.")


if __name__ == "__main__":
    main()
