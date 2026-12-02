import json
import os
from typing import Any

import boto3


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


def create_report_aws_clients() -> tuple[ReportQueueClient, ReportStorageClient]:
    """Instantiate SQS and S3 clients matching the report-worker configuration."""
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
