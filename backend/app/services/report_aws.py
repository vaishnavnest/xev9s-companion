import json
import os
from pathlib import Path, PurePosixPath
from typing import Any

import boto3
from backend.app.core.exceptions import ReportNotFoundError


class LocalReportQueueClient:
    """No-op queue client for Kubernetes local mode where worker polls MongoDB."""

    def enqueue_report(self, payload: dict[str, Any]) -> None:
        """Skip SQS dispatch because MongoDB already holds the 'requested' record."""
        _ = payload


class LocalReportStorageClient:
    """Filesystem storage client reading generated reports from LOCAL_REPORTS_DIR."""

    def __init__(self, local_dir: str | Path) -> None:
        self.local_dir = Path(local_dir).resolve()

    def _resolve_safe_path(self, object_key: str) -> Path:
        raw_key = str(object_key or "").strip().replace("\\", "/")
        posix_key = PurePosixPath(raw_key)
        if not raw_key or posix_key.is_absolute() or ".." in posix_key.parts:
            raise ValueError("Invalid report object key")
        target = (self.local_dir / Path(*posix_key.parts)).resolve()
        if not target.is_relative_to(self.local_dir):
            raise ValueError("Invalid report object key")
        return target

    def download_bytes(self, object_key: str) -> bytes:
        """Read raw bytes for a completed report from the shared local volume."""
        target = self._resolve_safe_path(object_key)
        if not target.is_file():
            raise ReportNotFoundError(f"Report file not found for {object_key}")
        return target.read_bytes()


class ReportQueueClient:
    """SQS client wrapper for dispatching report generation jobs."""

    def __init__(self, sqs_client: Any, queue_url: str) -> None:
        self.sqs_client = sqs_client
        self.queue_url = queue_url

    def enqueue_report(self, payload: dict[str, Any]) -> None:
        """Send a report generation message to the configured SQS queue."""
        self.sqs_client.send_message(
            QueueUrl=self.queue_url,
            MessageBody=json.dumps(payload),
        )


class ReportStorageClient:
    """S3 client wrapper for retrieving generated report files."""

    def __init__(self, s3_client: Any, bucket_name: str) -> None:
        self.s3_client = s3_client
        self.bucket_name = bucket_name

    def download_bytes(self, object_key: str) -> bytes:
        """Download raw bytes for a generated report object from S3."""
        response = self.s3_client.get_object(
            Bucket=self.bucket_name,
            Key=object_key,
        )
        return response["Body"].read()


def create_report_aws_clients() -> tuple[Any, Any]:
    """Instantiate SQS/S3 clients (aws mode) or local PV clients (local K8s mode)."""
    worker_mode = os.getenv("WORKER_MODE", "aws").lower().strip()
    if worker_mode == "local":
        local_dir = os.getenv("LOCAL_REPORTS_DIR", "/data/reports")
        return LocalReportQueueClient(), LocalReportStorageClient(local_dir)
    if worker_mode != "aws":
        raise ValueError(f"Unsupported WORKER_MODE: {worker_mode}")

    endpoint_url = os.getenv("AWS_ENDPOINT_URL", "http://localstack:4566")
    region_name = os.getenv("AWS_REGION", "us-east-1")
    queue_url = os.getenv(
        "REPORT_QUEUE_URL",
        f"{endpoint_url.rstrip('/')}/000000000000/xev9s-report-queue",
    )
    bucket_name = os.getenv("REPORT_BUCKET_NAME", "xev9s-reports")

    aws_kwargs: dict[str, Any] = {
        "region_name": region_name,
        "endpoint_url": endpoint_url,
    }
    access_key = os.getenv("AWS_ACCESS_KEY_ID")
    secret_key = os.getenv("AWS_SECRET_ACCESS_KEY")
    if access_key and secret_key:
        aws_kwargs["aws_access_key_id"] = access_key
        aws_kwargs["aws_secret_access_key"] = secret_key

    sqs_client = boto3.client("sqs", **aws_kwargs)
    s3_client = boto3.client("s3", **aws_kwargs)
    return (
        ReportQueueClient(sqs_client, queue_url),
        ReportStorageClient(s3_client, bucket_name),
    )
