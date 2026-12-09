"""Prometheus metrics and OpenTelemetry instrumentation for XEV 9S Backend (PRD §4.11.2)."""

from __future__ import annotations

import logging
import time
from datetime import UTC, datetime
from typing import Any

from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

logger = logging.getLogger(__name__)

_LATENCY_BUCKETS = (0.01, 0.05, 0.1, 0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0)

HTTP_REQUESTS_TOTAL = Counter(
    "http_requests_total", "Total HTTP requests", ["method", "path", "status"]
)
HTTP_REQUEST_DURATION = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["method", "path"], buckets=_LATENCY_BUCKETS
)
HTTP_ERRORS_TOTAL = Counter(
    "http_errors_total", "Total HTTP error responses (4xx/5xx)", ["method", "path", "status"]
)
TELEMETRY_PROCESSED_TOTAL = Counter(
    "backend_telemetry_processed_total", "Telemetry updates processed", ["operating_state"]
)
TELEMETRY_DURATION_SECONDS = Histogram(
    "backend_telemetry_duration_seconds", "Telemetry state update duration", buckets=_LATENCY_BUCKETS
)
TELEMETRY_PROPAGATION_SECONDS = Histogram(
    "telemetry_propagation_seconds", "End-to-end telemetry propagation delay", buckets=_LATENCY_BUCKETS
)
VEHICLE_STATE_CHANGES_TOTAL = Counter(
    "backend_vehicle_state_changes_total", "Vehicle operating state transitions", ["state"]
)
REMOTE_COMMANDS_TOTAL = Counter(
    "remote_commands_total", "Remote command outcomes", ["operation", "result"]
)
COMMAND_COMPLETION_SECONDS = Histogram(
    "command_completion_seconds", "Remote command completion duration", buckets=_LATENCY_BUCKETS
)
CHARGING_SESSIONS_TOTAL = Counter(
    "charging_sessions_total", "Charging session events processed", ["event"]
)
TRIPS_PROCESSED_TOTAL = Counter(
    "trips_processed_total", "Trip lifecycle events processed", ["event"]
)
REPORTS_SUBMITTED_TOTAL = Counter(
    "reports_submitted_total", "Report jobs submitted", ["report_type", "format"]
)


def _configure_otel(app: FastAPI) -> None:
    """Enable OpenTelemetry FastAPI tracing if opentelemetry packages are installed."""
    try:
        from opentelemetry import trace
        from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor
        from opentelemetry.sdk.resources import Resource
        from opentelemetry.sdk.trace import TracerProvider

        resource = Resource.create({"service.name": "xev9s-backend"})
        trace.set_tracer_provider(TracerProvider(resource=resource))
        FastAPIInstrumentor.instrument_app(app, excluded_urls="/metrics,/health,/health/database")
    except Exception as exc:  # noqa: BLE001
        logger.debug("OpenTelemetry instrumentation skipped: %s", exc)


def register_metrics_and_otel(app: FastAPI) -> None:
    """Register Prometheus HTTP middleware, /metrics endpoint, and OpenTelemetry."""
    _configure_otel(app)

    @app.middleware("http")
    async def prometheus_http_middleware(request: Request, call_next) -> Response:
        if request.url.path == "/metrics":
            return await call_next(request)
        start = time.perf_counter()
        status = 500
        try:
            response = await call_next(request)
            status = response.status_code
            return response
        finally:
            duration = time.perf_counter() - start
            route = request.scope.get("route")
            path = getattr(route, "path", request.url.path)
            status_str = str(status)
            HTTP_REQUESTS_TOTAL.labels(method=request.method, path=path, status=status_str).inc()
            HTTP_REQUEST_DURATION.labels(method=request.method, path=path).observe(duration)
            if status >= 400:
                HTTP_ERRORS_TOTAL.labels(method=request.method, path=path, status=status_str).inc()

    @app.get("/metrics", include_in_schema=False)
    def metrics_endpoint() -> Response:
        return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)


def record_telemetry_metrics(previous: dict[str, Any] | None, adjusted: Any, elapsed_s: float) -> None:
    """Record telemetry processing count, state-change, duration, and propagation SLI."""
    raw_state = getattr(adjusted, "operating_state", "unknown")
    op_state = str(getattr(raw_state, "value", raw_state))
    TELEMETRY_PROCESSED_TOTAL.labels(operating_state=op_state).inc()
    TELEMETRY_DURATION_SECONDS.observe(elapsed_s)
    if previous is None or previous.get("operating_state") != op_state:
        VEHICLE_STATE_CHANGES_TOTAL.labels(state=op_state).inc()
    ts = getattr(adjusted, "timestamp", None)
    if isinstance(ts, datetime):
        ts_utc = ts if ts.tzinfo else ts.replace(tzinfo=UTC)
        delay = max(0.0, (datetime.now(UTC) - ts_utc).total_seconds())
        TELEMETRY_PROPAGATION_SECONDS.observe(delay)
