"""Structured JSON logging with correlation IDs and sensitive-data redaction (PRD §4.11.2)."""

from __future__ import annotations

import json
import logging
import os
import re
import sys
import time
from contextvars import ContextVar
from datetime import UTC, datetime
from typing import Any
from uuid import uuid4

from fastapi import FastAPI, Request, Response

correlation_id_var: ContextVar[str] = ContextVar("correlation_id", default="-")
operation_result_var: ContextVar[str] = ContextVar("operation_result", default="-")

_SENSITIVE_PATTERNS = [
    (re.compile(r"(Bearer\s+)[A-Za-z0-9\-._~+/]+=*", re.IGNORECASE), r"\1[REDACTED]"),
    (
        re.compile(
            r"(password|passwd|secret|token|jwt|pairing_code|api_key|aws_secret_access_key)"
            r"(\s*[:=]\s*['\"]?)([^\s,'\"&}]+)",
            re.IGNORECASE,
        ),
        r"\1\2[REDACTED]",
    ),
    (re.compile(r"(mongodb(?:\+srv)?://[^:/\s]+:)([^@/\s]+)(@)", re.IGNORECASE), r"\1[REDACTED]\3"),
]


def redact_sensitive(text: str) -> str:
    """Mask tokens, passwords, pairing codes, and DB credentials in log strings."""
    result = text
    for pattern, repl in _SENSITIVE_PATTERNS:
        result = pattern.sub(repl, result)
    return result


class JsonLogFormatter(logging.Formatter):
    """Format log records as single-line JSON with required SRE fields."""

    def __init__(self, service_name: str) -> None:
        super().__init__()
        self.service_name = service_name

    def format(self, record: logging.LogRecord) -> str:
        ts = datetime.fromtimestamp(record.created, tz=UTC).strftime("%Y-%m-%dT%H:%M:%S.%fZ")
        payload: dict[str, Any] = {
            "timestamp": ts,
            "severity": record.levelname,
            "service_name": self.service_name,
            "correlation_id": getattr(record, "correlation_id", None) or correlation_id_var.get(),
            "operation_result": getattr(record, "operation_result", None) or operation_result_var.get(),
            "logger": record.name,
            "message": redact_sensitive(record.getMessage()),
        }
        for key in ("method", "path", "status_code", "duration_ms", "vehicle_id"):
            val = getattr(record, key, None)
            if val is not None:
                payload[key] = val
        if record.exc_info:
            payload["exception"] = redact_sensitive(self.formatException(record.exc_info))
        return json.dumps(payload, default=str)


def configure_logging(service_name: str | None = None, level: str | None = None) -> None:
    """Configure root logger to emit structured JSON to stdout."""
    svc = service_name or os.getenv("SERVICE_NAME", "xev9s-backend")
    lvl_name = (level or os.getenv("LOG_LEVEL", "INFO")).upper()
    lvl = getattr(logging, lvl_name, logging.INFO)

    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonLogFormatter(svc))

    root = logging.getLogger()
    root.handlers.clear()
    root.addHandler(handler)
    root.setLevel(lvl)

    for noisy in ("uvicorn.access", "pymongo", "urllib3"):
        logging.getLogger(noisy).setLevel(logging.WARNING)


def register_correlation_middleware(app: FastAPI) -> None:
    """Attach correlation-ID propagation and structured HTTP access logging."""
    req_logger = logging.getLogger("xev9s.http")

    @app.middleware("http")
    async def correlation_and_access_log(request: Request, call_next) -> Response:
        cid = request.headers.get("X-Correlation-ID") or request.headers.get("X-Request-ID") or uuid4().hex[:12]
        token_cid = correlation_id_var.set(cid)
        start = time.perf_counter()
        status_code = 500
        try:
            response = await call_next(request)
            status_code = response.status_code
            response.headers["X-Correlation-ID"] = cid
            return response
        finally:
            duration_ms = round((time.perf_counter() - start) * 1000, 2)
            op_result = "success" if status_code < 400 else ("client_error" if status_code < 500 else "error")
            req_logger.info(
                "%s %s -> %s (%.2fms)",
                request.method,
                request.url.path,
                status_code,
                duration_ms,
                extra={
                    "correlation_id": cid,
                    "operation_result": op_result,
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": status_code,
                    "duration_ms": duration_ms,
                },
            )
            correlation_id_var.reset(token_cid)
