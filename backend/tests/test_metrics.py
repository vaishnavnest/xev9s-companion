"""Unit tests for Prometheus metrics and OpenTelemetry registration."""

from __future__ import annotations

import unittest

from backend.app.core.metrics import (
    CHARGING_SESSIONS_TOTAL,
    REMOTE_COMMANDS_TOTAL,
    REPORTS_SUBMITTED_TOTAL,
    TELEMETRY_PROCESSED_TOTAL,
    TRIPS_PROCESSED_TOTAL,
    register_metrics_and_otel,
)
from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient


class MetricsTests(unittest.TestCase):
    def test_metrics_endpoint_records_http_and_domain_metrics(self) -> None:
        app = FastAPI()
        register_metrics_and_otel(app)

        @app.get("/ok")
        def ok() -> dict[str, str]:
            return {"status": "ok"}

        @app.get("/boom")
        def boom() -> None:
            raise HTTPException(status_code=500, detail="boom")

        TELEMETRY_PROCESSED_TOTAL.labels(operating_state="parked").inc()
        REMOTE_COMMANDS_TOTAL.labels(operation="lock", result="succeeded").inc()
        CHARGING_SESSIONS_TOTAL.labels(event="charging_started").inc()
        TRIPS_PROCESSED_TOTAL.labels(event="completed").inc()
        REPORTS_SUBMITTED_TOTAL.labels(report_type="trip", format="pdf").inc()

        client = TestClient(app)
        self.assertEqual(client.get("/ok").status_code, 200)
        self.assertEqual(client.get("/boom").status_code, 500)

        metrics_resp = client.get("/metrics")
        self.assertEqual(metrics_resp.status_code, 200)
        body = metrics_resp.text
        for name in (
            "http_requests_total",
            "http_request_duration_seconds",
            "http_errors_total",
            "backend_telemetry_processed_total",
            "remote_commands_total",
            "charging_sessions_total",
            "trips_processed_total",
            "reports_submitted_total",
        ):
            self.assertIn(name, body)


if __name__ == "__main__":
    unittest.main()
