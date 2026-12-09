"""Structured JSON logging for XEV 9S Vehicle Simulator (PRD §4.11.2)."""

from __future__ import annotations

import json
import logging
import os
import re
import sys
from datetime import UTC, datetime
from typing import Any

_SENSITIVE_PATTERNS = [
    (re.compile(r"(Bearer\s+)[A-Za-z0-9\-._~+/]+=*", re.IGNORECASE), r"\1[REDACTED]"),
    (
        re.compile(r"(password|secret|token|pairing_code|api_key)(\s*[:=]\s*['\"]?)([^\s,'\"&}]+)", re.IGNORECASE),
        r"\1\2[REDACTED]",
    ),
]


def _redact(text: str) -> str:
    for pattern, repl in _SENSITIVE_PATTERNS:
        text = pattern.sub(repl, text)
    return text


class SimulatorJsonFormatter(logging.Formatter):
    """Emit single-line JSON logs with timestamp, severity, service_name, correlation_id, operation_result."""

    def __init__(self, service_name: str = "xev9s-vehicle-simulator") -> None:
        super().__init__()
        self.service_name = service_name

    def format(self, record: logging.LogRecord) -> str:
        ts = datetime.fromtimestamp(record.created, tz=UTC).strftime("%Y-%m-%dT%H:%M:%S.%fZ")
        op_res = getattr(record, "operation_result", None) or ("error" if record.levelno >= logging.ERROR else "ok")
        payload: dict[str, Any] = {
            "timestamp": ts,
            "severity": record.levelname,
            "service_name": self.service_name,
            "correlation_id": getattr(record, "correlation_id", "-"),
            "operation_result": op_res,
            "logger": record.name,
            "message": _redact(record.getMessage()),
        }
        if record.exc_info:
            payload["exception"] = _redact(self.formatException(record.exc_info))
        return json.dumps(payload, default=str)


def configure_simulator_logging() -> None:
    """Configure root logger for the simulator to emit structured JSON to stdout."""
    lvl = getattr(logging, os.getenv("LOG_LEVEL", "INFO").upper(), logging.INFO)
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(SimulatorJsonFormatter())
    root = logging.getLogger()
    root.handlers.clear()
    root.addHandler(handler)
    root.setLevel(lvl)
