"""AWS Simulation / LocalStack (Target 1) post-deployment verification collector (PRD §4.10)."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from deploy_report import http_get_json, run_smoke_checks

COMPOSE_CONTAINERS = [
    ("mongodb", "xev9s-mongodb"),
    ("mosquitto", "xev9s-mosquitto"),
    ("backend", "xev9s-backend"),
    ("frontend", "xev9s-frontend"),
    ("simulator", "xev9s-simulator"),
    ("localstack", "xev9s-localstack"),
    ("report-worker", "xev9s-report-worker"),
]


def _run_cmd(cmd: list[str], timeout_s: int = 120) -> tuple[int, str, str]:
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout_s, check=False)
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()


def parse_compose_containers(inspect_list: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Extract container status, restarts, image tags, and digests from docker inspect JSON."""
    by_name = {item.get("Name", "").lstrip("/"): item for item in inspect_list}
    workloads: list[dict[str, Any]] = []
    for app, cname in COMPOSE_CONTAINERS:
        info = by_name.get(cname)
        if not info:
            workloads.append(
                {
                    "pod": cname,
                    "app": app,
                    "phase": "Missing",
                    "ready": False,
                    "restarts": 0,
                    "image": "unknown",
                    "image_digest": "unavailable",
                    "failure_reason": "Container not found",
                }
            )
            continue
        state = info.get("State") or {}
        health = (state.get("Health") or {}).get("Status", "")
        running = bool(state.get("Running", False))
        ready = running and health in ("", "healthy")
        digests = (info.get("ImageRepoDigests") or []) or []
        digest = digests[0] if digests else (info.get("Image") or "unavailable")
        failure_reason = ""
        if not ready:
            failure_reason = f"status={state.get('Status', 'unknown')}, health={health or 'none'}"
        workloads.append(
            {
                "pod": cname,
                "app": app,
                "phase": "Running" if running else str(state.get("Status", "Stopped")).capitalize(),
                "ready": ready,
                "restarts": int(info.get("RestartCount", 0)),
                "image": (info.get("Config") or {}).get("Image", "unknown"),
                "image_digest": digest,
                "failure_reason": failure_reason,
            }
        )
    return workloads


def check_localstack_services(localstack_url: str) -> dict[str, Any]:
    """Verify LocalStack SQS and S3 services are running."""
    code, body = http_get_json(f"{localstack_url.rstrip('/')}/_localstack/health")
    services = body.get("services", {}) if isinstance(body, dict) else {}
    sqs_ok = services.get("sqs") in ("running", "available")
    s3_ok = services.get("s3") in ("running", "available")
    passed = code == 200 and sqs_ok and s3_ok
    return {
        "workload": "localstack/sqs+s3",
        "kind": "localstack",
        "passed": passed,
        "detail": f"HTTP {code}, sqs={services.get('sqs', 'unknown')}, s3={services.get('s3', 'unknown')}",
    }


def collect_aws_sim_live(
    compose_file: str,
    timeout_s: int,
    auto_rollback: bool,
    api_url: str,
    frontend_url: str,
    localstack_url: str,
) -> dict[str, Any]:
    """Execute Docker Compose + LocalStack readiness, smoke, E2E, and log checks."""
    t0 = time.monotonic()
    started_at = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    readiness: list[dict[str, Any]] = []
    rollback: dict[str, Any] = {"triggered": False, "status": "not_needed", "recovery_action": "None"}

    deadline = time.monotonic() + timeout_s
    inspect_list: list[dict[str, Any]] = []
    while time.monotonic() < deadline:
        names = [cname for _, cname in COMPOSE_CONTAINERS]
        rc, out, _ = _run_cmd(["docker", "inspect", *names], timeout_s=20)
        if out.startswith("["):
            inspect_list = json.loads(out)
        workloads = parse_compose_containers(inspect_list)
        if rc == 0 and all(w["ready"] for w in workloads):
            break
        time.sleep(2)

    workloads = parse_compose_containers(inspect_list)
    for w in workloads:
        readiness.append(
            {
                "workload": f"compose/{w['app']}",
                "kind": "compose",
                "passed": w["ready"],
                "detail": "Healthy/Running" if w["ready"] else (w["failure_reason"] or w["phase"]),
            }
        )
    readiness.append(check_localstack_services(localstack_url))

    failed = [w["app"] for w in workloads if not w["ready"]]
    if failed and auto_rollback:
        compose_args = ["-f", compose_file]
        if Path("release-compose.override.yml").exists():
            compose_args.extend(["-f", "release-compose.override.yml"])
        rc, out, err = _run_cmd(["docker", "compose", *compose_args, "up", "-d", "--no-build", *failed], timeout_s=60)
        rollback = {
            "triggered": True,
            "target": ", ".join(failed),
            "reason": f"Unhealthy Compose service(s): {', '.join(failed)}",
            "recovery_action": f"Executed docker compose up -d on {', '.join(failed)}",
            "status": "restored" if rc == 0 else (err or out),
        }

    smoke = run_smoke_checks(frontend_url, api_url)
    e2e_env = {**os.environ, "E2E_API_URL": api_url, "E2E_FRONTEND_URL": frontend_url, "E2E_TEST_REPORTS": "1"}
    e2e_script = str(Path(__file__).with_name("e2e_tests.py"))
    e2e_t0 = time.monotonic()
    e2e_proc = subprocess.run([sys.executable, e2e_script], env=e2e_env, capture_output=True, text=True, timeout=180)
    e2e_duration = round(time.monotonic() - e2e_t0, 1)

    error_logs: dict[str, list[str]] = {}
    for app, cname in COMPOSE_CONTAINERS:
        l_rc, l_out, l_err = _run_cmd(["docker", "logs", "--since", "5m", "--tail", "200", cname], timeout_s=15)
        combined = f"{l_out}\n{l_err}"
        if l_rc == 0 and combined.strip():
            errs = [ln for ln in combined.splitlines() if re.search(r"\b(ERROR|CRITICAL|Traceback)\b", ln)]
            if errs:
                error_logs[app] = errs[-10:]

    return {
        "started_at_utc": started_at,
        "duration_seconds": round(time.monotonic() - t0, 1),
        "readiness_checks": readiness,
        "workloads": workloads,
        "smoke_checks": smoke,
        "e2e_result": {"exit_code": e2e_proc.returncode, "duration_seconds": e2e_duration, "output": f"{e2e_proc.stdout}\n{e2e_proc.stderr}".strip()},
        "error_logs": error_logs,
        "rollback": rollback,
    }
