"""Lightweight Prometheus exporter for LocalStack SQS queue depth (PRD §4.11.3 Dashboard 3)."""

from __future__ import annotations

import os
import re
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

QUEUE_URL = os.getenv("REPORT_QUEUE_URL", "http://localstack:4566/000000000000/xev9s-report-queue")
PORT = int(os.getenv("EXPORTER_PORT", "9103"))


def _fetch_sqs_attributes() -> tuple[int, int]:
    """Query LocalStack SQS GetQueueAttributes via Query API (no boto3 required)."""
    params = urllib.parse.urlencode(
        {"Action": "GetQueueAttributes", "AttributeName.1": "All", "Version": "2012-11-05"}
    )
    url = f"{QUEUE_URL}?{params}"
    try:
        with urllib.request.urlopen(url, timeout=3) as resp:
            xml = resp.read().decode("utf-8", errors="replace")
        vis = re.search(r"<Name>ApproximateNumberOfMessages</Name>\s*<Value>(\d+)</Value>", xml)
        inflight = re.search(r"<Name>ApproximateNumberOfMessagesNotVisible</Name>\s*<Value>(\d+)</Value>", xml)
        return int(vis.group(1)) if vis else 0, int(inflight.group(1)) if inflight else 0
    except (urllib.error.URLError, TimeoutError, ValueError):
        return 0, 0


class MetricsHandler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:
        if self.path != "/metrics":
            self.send_response(404)
            self.end_headers()
            return
        pending, inflight = _fetch_sqs_attributes()
        body = (
            "# HELP aws_sqs_approximate_number_of_messages Pending messages in SQS queue\n"
            "# TYPE aws_sqs_approximate_number_of_messages gauge\n"
            f'aws_sqs_approximate_number_of_messages{{queue="xev9s-report-queue"}} {pending}\n'
            "# HELP aws_sqs_approximate_number_of_messages_in_flight In-flight messages in SQS queue\n"
            "# TYPE aws_sqs_approximate_number_of_messages_in_flight gauge\n"
            f'aws_sqs_approximate_number_of_messages_in_flight{{queue="xev9s-report-queue"}} {inflight}\n'
        ).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format: str, *args) -> None:  # noqa: A002
        return


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", PORT), MetricsHandler).serve_forever()
