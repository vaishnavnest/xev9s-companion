"""Prometheus exporter for CI/CD build and deployment reports (PRD §4.11.3 Dashboard 5)."""

from __future__ import annotations

import glob
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

REPORTS_DIR = os.getenv("DELIVERY_REPORTS_DIR", "/reports")
PORT = int(os.getenv("EXPORTER_PORT", "9104"))


def _render_metrics() -> str:
    lines: list[str] = [
        "# HELP cd_deployment_outcome Latest deployment outcome (1=SUCCESS, 0=FAILED)",
        "# TYPE cd_deployment_outcome gauge",
        "# HELP cd_deployment_duration_seconds Latest deployment verification duration",
        "# TYPE cd_deployment_duration_seconds gauge",
        "# HELP cd_rollback_count Rollback triggered indicator (1=triggered, 0=none)",
        "# TYPE cd_rollback_count gauge",
        "# HELP cd_failed_checks_count Failed checks count in deployment report",
        "# TYPE cd_failed_checks_count gauge",
    ]
    for path_str in sorted(glob.glob(f"{REPORTS_DIR}/deployment-report*.json")):
        try:
            data = json.loads(Path(path_str).read_text(encoding="utf-8-sig"))
        except (OSError, json.JSONDecodeError):
            continue
        env = str(data.get("target_environment", "unknown"))
        ver = str(data.get("release_version", "unknown"))
        outcome = 1 if data.get("outcome") == "SUCCESS" else 0
        dur = float(data.get("deployment_duration_seconds") or 0.0)
        rb = 1 if (data.get("rollback") or {}).get("triggered") else 0
        failed = len(data.get("failed_checks") or [])
        lbl = f'environment="{env}",version="{ver}"'
        lines.append(f"cd_deployment_outcome{{{lbl}}} {outcome}")
        lines.append(f"cd_deployment_duration_seconds{{{lbl}}} {dur}")
        lines.append(f"cd_rollback_count{{{lbl}}} {rb}")
        lines.append(f"cd_failed_checks_count{{{lbl}}} {failed}")

    build_path = Path(REPORTS_DIR) / "build-report.json"
    if build_path.is_file():
        try:
            b = json.loads(build_path.read_text(encoding="utf-8-sig"))
            res = 1 if b.get("overall_result") == "success" else 0
            lines.extend([
                "# HELP ci_build_result Latest CI build result (1=success, 0=failure)",
                "# TYPE ci_build_result gauge",
                f'ci_build_result{{ref="{b.get("branch_or_ref", "dev")}"}} {res}',
                "# HELP ci_build_duration_seconds Latest CI build duration",
                "# TYPE ci_build_duration_seconds gauge",
                f'ci_build_duration_seconds{{ref="{b.get("branch_or_ref", "dev")}"}} {float(b.get("duration_seconds") or 0.0)}',
            ])
        except (OSError, json.JSONDecodeError):
            pass
    return "\n".join(lines) + "\n"


class DeliveryHandler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:
        if self.path != "/metrics":
            self.send_response(404)
            self.end_headers()
            return
        body = _render_metrics().encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format: str, *args) -> None:  # noqa: A002
        return


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", PORT), DeliveryHandler).serve_forever()
