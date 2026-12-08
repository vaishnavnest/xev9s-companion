"""Shared smoke checks, E2E parsing, and Markdown/JSON report rendering (PRD §4.10)."""

from __future__ import annotations

import argparse
import json
import re
import urllib.error
import urllib.request
from datetime import UTC, datetime
from typing import Any

E2E_CHECK_PATTERNS = [
    ("Health & Proxy", r"\[PASS\] Health checks.*"),
    ("Auth & Vehicle Pairing", r"\[PASS\] Auth & Vehicle Association.*"),
    ("Telemetry Update & API Verification", r"\[PASS\] E2E Test 1 \(Telemetry/Dashboard\).*"),
    ("Remote Command & Simulator Result", r"\[PASS\] E2E Test 2 \(Remote Command\).*"),
    ("Charging Preferences & History", r"\[PASS\] E2E Test 3 \(Charging Preferences.*"),
    ("Trips & Analytics API", r"\[PASS\] E2E Test 4 \(Trips & Analytics.*"),
    ("Location & Connectivity", r"\[PASS\] Location API.*"),
    ("Notifications & History", r"\[PASS\] Notifications & History API.*"),
    ("Report Generation Workflow", r"\[PASS\] AWS Simulation Report E2E.*"),
    ("Live WebSocket Telemetry", r"\[PASS\] WebSocket.*"),
]


def http_get_json(url: str, timeout_s: int = 10) -> tuple[int, Any]:
    """Perform an HTTP GET and return (status_code, parsed_json_or_text)."""
    req = urllib.request.Request(url, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout_s) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            try:
                return resp.status, json.loads(raw)
            except json.JSONDecodeError:
                return resp.status, raw
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode("utf-8", errors="replace")
    except Exception as exc:  # noqa: BLE001
        return 0, str(exc)


def run_smoke_checks(frontend_url: str, api_url: str) -> dict[str, Any]:
    """Run Frontend, Backend health, and Database connectivity smoke checks."""
    fe_code, fe_body = http_get_json(f"{frontend_url.rstrip('/')}/healthz")
    api_code, api_body = http_get_json(f"{api_url.rstrip('/')}/health")
    db_code, db_body = http_get_json(f"{api_url.rstrip('/')}/health/database")
    api_status = api_body.get("status") if isinstance(api_body, dict) else str(api_body)
    db_status = db_body.get("database") if isinstance(db_body, dict) else str(db_body)
    return {
        "frontend_healthz": {"passed": fe_code == 200, "status_code": fe_code, "detail": "OK" if fe_code == 200 else str(fe_body)},
        "backend_health": {"passed": api_code == 200 and api_status == "healthy", "status_code": api_code, "detail": api_status},
        "database_connectivity": {"passed": db_code == 200 and db_status == "connected", "status_code": db_code, "detail": db_status},
    }


def parse_e2e_output(output: str, exit_code: int) -> dict[str, Any]:
    """Parse E2E suite stdout into per-check pass/fail entries."""
    checks: list[dict[str, Any]] = []
    for label, pattern in E2E_CHECK_PATTERNS:
        matches = re.findall(pattern, output)
        if matches:
            checks.append({"name": label, "passed": True, "detail": matches[-1].strip()})
        else:
            detail = "Not observed in E2E output" if exit_code != 0 else "Skipped or not run"
            checks.append({"name": label, "passed": False, "detail": detail})
    return {"passed": exit_code == 0 and all(c["passed"] for c in checks), "exit_code": exit_code, "checks": checks}


def _cell(val: Any) -> str:
    return " ".join(str(val).replace("|", "\\|").splitlines()).strip()


def build_report_data(args: argparse.Namespace, workloads: list[dict[str, Any]], data: dict[str, Any]) -> dict[str, Any]:
    """Assemble structured report covering all 10 PRD §4.10.1 items."""
    readiness_checks = data.get("readiness_checks") or []
    smoke_checks = data.get("smoke_checks") or {}
    e2e_raw = data.get("e2e_result") or {"exit_code": 1, "output": "", "duration_seconds": 0}
    e2e_parsed = parse_e2e_output(e2e_raw.get("output", ""), int(e2e_raw.get("exit_code", 1)))
    error_logs = data.get("error_logs") or {}
    rollback = data.get("rollback") or {"triggered": False, "status": "not_needed", "recovery_action": "None"}

    failed_checks: list[str] = []
    for rc in readiness_checks:
        if not rc.get("passed"):
            failed_checks.append(f"Readiness `{rc['workload']}`: {_cell(rc.get('detail', 'failed'))}")
    for w in workloads:
        if not w["ready"] or w["phase"] != "Running":
            detail = w["failure_reason"] or f"phase={w['phase']}, ready={w['ready']}"
            failed_checks.append(f"Workload `{w['pod']}`: {_cell(detail)}")
    for key, label in [
        ("frontend_healthz", "Frontend `/healthz`"),
        ("backend_health", "Backend `/api/health`"),
        ("database_connectivity", "Database `/api/health/database`"),
    ]:
        sc = smoke_checks.get(key, {})
        if not sc.get("passed"):
            failed_checks.append(f"Smoke Check {label}: status={sc.get('status_code')} ({sc.get('detail')})")
    if not e2e_parsed["passed"]:
        for ec in e2e_parsed["checks"]:
            if not ec["passed"]:
                failed_checks.append(f"E2E `{ec['name']}`: {ec['detail']}")

    total_restarts = sum(w["restarts"] for w in workloads)
    if total_restarts > args.max_restarts:
        failed_checks.append(f"Workload restarts ({total_restarts}) exceeded threshold ({args.max_restarts})")

    outcome = "SUCCESS" if not failed_checks and not rollback.get("triggered") else "FAILED"
    return {
        "release_version": args.release_version,
        "target_environment": args.target_environment,
        "target_type": getattr(args, "target_type", "kubernetes"),
        "namespace": args.namespace,
        "overlay": args.overlay,
        "timestamp_utc": data.get("started_at_utc") or datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "deployment_duration_seconds": data.get("duration_seconds", 0),
        "outcome": outcome,
        "workloads": workloads,
        "readiness_checks": readiness_checks,
        "smoke_checks": smoke_checks,
        "e2e_results": e2e_parsed,
        "e2e_duration_seconds": e2e_raw.get("duration_seconds", 0),
        "total_restarts": total_restarts,
        "error_logs": error_logs,
        "failed_checks": failed_checks,
        "rollback": rollback,
    }


def render_markdown(report: dict[str, Any]) -> str:
    """Render a self-contained Markdown deployment verification report."""
    rb = report["rollback"]
    recovery = rb.get("recovery_action") or "None"
    if rb.get("triggered") and rb.get("status"):
        recovery = f"{recovery} ({rb['status']})"

    lines = [
        f"# XEV 9S Post-Deployment Verification Report — `{report['outcome']}`",
        "",
        "| Property | Value |",
        "|:---|:---|",
        f"| **Release Version** | `{report['release_version']}` |",
        f"| **Target Environment** | `{report['target_environment']}` (`{report['target_type']}`) |",
        f"| **Deployment Outcome** | **{report['outcome']}** |",
        f"| **Timestamp (UTC)** | `{report['timestamp_utc']}` |",
        f"| **Deployment Duration** | `{report['deployment_duration_seconds']}s` (E2E: `{report['e2e_duration_seconds']}s`) |",
        f"| **Total Restarts** | `{report['total_restarts']}` |",
        f"| **Failed Checks** | `{len(report['failed_checks'])}` |",
        f"| **Recovery / Rollback Action** | {_cell(recovery)} |",
        "",
        "## 1. Deployment Versions & Image Digests",
        "",
        "| Workload | Phase | Ready | Restarts | Image | Image Digest |",
        "|:---|:---|:---:|---:|:---|:---|",
    ]
    for w in report["workloads"]:
        ready_str = "PASS" if w["ready"] else f"FAIL ({_cell(w['failure_reason']) or 'NotReady'})"
        lines.append(f"| `{w['pod']}` | `{w['phase']}` | {ready_str} | {w['restarts']} | `{w['image']}` | `{w['image_digest']}` |")

    lines.extend(["", "## 2. Readiness & Health / Smoke Checks", "", "| Check | Result | Detail |", "|:---|:---:|:---|"])
    for rc in report["readiness_checks"]:
        lines.append(f"| Readiness: `{rc['workload']}` | {'PASS' if rc.get('passed') else 'FAIL'} | {_cell(rc.get('detail', ''))} |")
    for key, label in [
        ("frontend_healthz", "Smoke: Frontend `/healthz`"),
        ("backend_health", "Health: Backend `/api/health`"),
        ("database_connectivity", "Database: `/api/health/database`"),
    ]:
        sc = report["smoke_checks"].get(key, {})
        lines.append(f"| {label} | {'PASS' if sc.get('passed') else 'FAIL'} | HTTP {sc.get('status_code', 0)} — `{_cell(sc.get('detail', 'N/A'))}` |")

    lines.extend(["", "## 3. Critical End-to-End Test Results", "", "| E2E Check | Result | Observed Detail |", "|:---|:---:|:---|"])
    for ec in report["e2e_results"]["checks"]:
        lines.append(f"| {ec['name']} | {'PASS' if ec['passed'] else 'FAIL'} | `{_cell(ec['detail'])}` |")

    lines.extend(["", "## 4. Restarts, Errors & Rollback Details", ""])
    if report["failed_checks"]:
        lines.append("### Failed Checks")
        lines.extend(f"- **FAIL:** {fc}" for fc in report["failed_checks"])
        lines.append("")
    else:
        lines.append("- **Failed Checks:** None — all mandatory checks passed.")

    if report["error_logs"]:
        lines.append("- **Container Errors Observed:**")
        for svc, errs in report["error_logs"].items():
            lines.append(f"  - `{svc}`: {len(errs)} error line(s) (latest: `{_cell(errs[-1])[:140]}`)")
    else:
        lines.append("- **Container Errors Observed:** `0` error/traceback lines during verification window.")
    lines.append(f"- **Rollback / Recovery Triggered:** `{rb.get('triggered', False)}` — {_cell(recovery)}")
    return "\n".join(lines) + "\n"
