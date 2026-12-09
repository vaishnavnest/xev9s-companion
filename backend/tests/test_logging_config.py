"""Unit tests for structured JSON logging, redaction, and correlation IDs."""

from __future__ import annotations

import json
import logging
import unittest

from backend.app.core.logging_config import (
    JsonLogFormatter,
    correlation_id_var,
    redact_sensitive,
    register_correlation_middleware,
)
from fastapi import FastAPI
from fastapi.testclient import TestClient


class LoggingConfigTests(unittest.TestCase):
    def test_json_formatter_includes_required_fields_and_redacts_secrets(self) -> None:
        formatter = JsonLogFormatter(service_name="xev9s-backend")
        token_cid = correlation_id_var.set("corr-1234")
        try:
            record = logging.LogRecord(
                name="test.logger",
                level=logging.INFO,
                pathname=__file__,
                lineno=1,
                msg="Auth failed Bearer eyJhbGciOiJIUzI1NiJ9.abc password=MySecret123 mongodb://admin:s3cr3t@mongo:27017/db",
                args=(),
                exc_info=None,
            )
            record.operation_result = "client_error"
            parsed = json.loads(formatter.format(record))
        finally:
            correlation_id_var.reset(token_cid)

        self.assertEqual(parsed["severity"], "INFO")
        self.assertEqual(parsed["service_name"], "xev9s-backend")
        self.assertEqual(parsed["correlation_id"], "corr-1234")
        self.assertEqual(parsed["operation_result"], "client_error")
        self.assertIn("timestamp", parsed)
        self.assertNotIn("eyJhbGciOiJIUzI1NiJ9", parsed["message"])
        self.assertNotIn("MySecret123", parsed["message"])
        self.assertNotIn("s3cr3t", parsed["message"])

    def test_redact_sensitive_helper(self) -> None:
        raw = "pairing_code=PAIR-9007 token=tok_abc_123"
        cleaned = redact_sensitive(raw)
        self.assertNotIn("PAIR-9007", cleaned)
        self.assertNotIn("tok_abc_123", cleaned)

    def test_correlation_middleware_propagates_and_generates_id(self) -> None:
        app = FastAPI()
        register_correlation_middleware(app)

        @app.get("/ping")
        def ping() -> dict[str, str]:
            return {"cid": correlation_id_var.get()}

        client = TestClient(app)
        resp_custom = client.get("/ping", headers={"X-Correlation-ID": "trace-abc-99"})
        self.assertEqual(resp_custom.status_code, 200)
        self.assertEqual(resp_custom.headers.get("X-Correlation-ID"), "trace-abc-99")
        self.assertEqual(resp_custom.json()["cid"], "trace-abc-99")

        resp_auto = client.get("/ping")
        self.assertEqual(resp_auto.status_code, 200)
        self.assertTrue(resp_auto.headers.get("X-Correlation-ID"))


if __name__ == "__main__":
    unittest.main()
