"""Prometheus metrics server for XEV 9S Report Worker (PRD §4.11.2)."""

from __future__ import annotations

import logging
import os
import time
from collections.abc import Callable
from typing import Any

from prometheus_client import Counter, Histogram, start_http_server

logger = logging.getLogger(__name__)

REPORTS_COMPLETED_TOTAL = Counter(
    "reports_completed_total", "Completed report jobs", ["report_type", "format"]
)
REPORTS_FAILED_TOTAL = Counter(
    "reports_failed_total", "Failed report jobs", ["report_type", "format"]
)
REPORT_JOB_DURATION_SECONDS = Histogram(
    "report_job_duration_seconds",
    "Report job processing duration in seconds",
    buckets=(0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0),
)


def start_worker_metrics_server(port: int | None = None) -> None:
    """Start non-blocking Prometheus HTTP server on port 9102."""
    target_port = port if port is not None else int(os.getenv("METRICS_PORT", "9102"))
    try:
        start_http_server(target_port)
        logger.info("Report worker metrics server listening on :%s/metrics", target_port)
    except OSError as exc:
        logger.warning("Failed to start report worker metrics server on :%s: %s", target_port, exc)


def observe_report_job(payload: Any, fn: Callable[[], Any]) -> Any:
    """Execute a report job while recording duration and completed/failed counters."""
    rtype = str(payload.get("report_type", "trip")) if isinstance(payload, dict) else "unknown"
    fmt = str(payload.get("format", "pdf")) if isinstance(payload, dict) else "unknown"
    t0 = time.perf_counter()
    try:
        res = fn()
        REPORTS_COMPLETED_TOTAL.labels(report_type=rtype, format=fmt).inc()
        return res
    except Exception:
        REPORTS_FAILED_TOTAL.labels(report_type=rtype, format=fmt).inc()
        raise
    finally:
        REPORT_JOB_DURATION_SECONDS.observe(time.perf_counter() - t0)
