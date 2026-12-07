"""Kubernetes (Target 2) post-deployment verification collector (PRD §4.10)."""

from __future__ import annotations

import os
import re
import subprocess
import sys
import time
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from deploy_report import run_smoke_checks

REQUIRED_WORKLOADS = [
    ("statefulset", "mongodb"),
    ("deployment", "mosquitto"),
    ("deployment", "backend"),
    ("deployment", "report-worker"),
    ("deployment", "simulator"),
    ("deployment", "frontend"),
]


def _run_cmd(cmd: list[str], timeout_s: int = 120) -> tuple[int, str, str]:
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout_s, check=False)
    return proc.returncode, proc.stdout.strip(), proc.stderr.strip()


def parse_pods_snapshot(pods_json: dict[str, Any]) -> list[dict[str, Any]]:
    """Extract workload status, restarts, image tags, and digests from kubectl pods JSON."""
    workloads: list[dict[str, Any]] = []
    for pod in pods_json.get("items", []):
        meta = pod.get("metadata", {})
        status = pod.get("status", {})
        cs = (status.get("containerStatuses") or [{}])[0]
        waiting = (cs.get("state") or {}).get("waiting") or {}
        terminated = (cs.get("lastState") or {}).get("terminated") or {}

        failure_reason = ""
        if waiting.get("reason"):
            failure_reason = f"{waiting.get('reason')}: {waiting.get('message', '')}".strip(": ")
        elif terminated.get("reason") and terminated.get("exitCode", 0) != 0:
            failure_reason = f"Last exit {terminated.get('exitCode')} ({terminated.get('reason')})"

        spec_img = ((pod.get("spec", {}).get("containers") or [{}])[0]).get("image", "unknown")
        workloads.append(
            {
                "pod": meta.get("name", "unknown"),
                "app": (meta.get("labels") or {}).get("app", "unknown"),
                "phase": status.get("phase", "Unknown"),
                "ready": bool(cs.get("ready", False)),
                "restarts": int(cs.get("restartCount", 0)),
                "image": cs.get("image") or spec_img,
                "image_digest": cs.get("imageID") or "unavailable",
                "failure_reason": failure_reason,
            }
        )
    return workloads


def collect_k8s_live(
    namespace: str,
    overlay: str,
    apply_overlay: bool,
    timeout_s: int,
    auto_rollback: bool,
    api_url: str,
    frontend_url: str,
) -> dict[str, Any]:
    """Execute Kubernetes deployment, readiness, smoke, E2E, and log checks."""
    import json

    t0 = time.monotonic()
    started_at = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    readiness: list[dict[str, Any]] = []
    rollback: dict[str, Any] = {"triggered": False, "status": "not_needed", "recovery_action": "None"}

    if apply_overlay:
        rc, _, err = _run_cmd(["kubectl", "apply", "-k", overlay], timeout_s=60)
        if rc != 0:
            readiness.append({"workload": "kustomize-apply", "kind": "kustomize", "passed": False, "detail": err})

    failed_deps: list[str] = []
    for kind, name in REQUIRED_WORKLOADS:
        wt0 = time.monotonic()
        rc, out, err = _run_cmd(
            ["kubectl", "-n", namespace, "rollout", "status", f"{kind}/{name}", f"--timeout={timeout_s}s"],
            timeout_s=timeout_s + 15,
        )
        passed = rc == 0
        readiness.append(
            {
                "workload": f"{kind}/{name}",
                "kind": kind,
                "passed": passed,
                "duration_seconds": round(time.monotonic() - wt0, 1),
                "detail": out or err or ("Ready" if passed else "Timeout"),
            }
        )
        if not passed and kind == "deployment":
            failed_deps.append(name)

    _, pods_raw, _ = _run_cmd(["kubectl", "-n", namespace, "get", "pods", "-o", "json"], timeout_s=30)
    pods_json = json.loads(pods_raw) if pods_raw else {"items": []}

    if failed_deps and auto_rollback:
        rb_results = []
        for dep in failed_deps:
            _run_cmd(["kubectl", "-n", namespace, "rollout", "undo", f"deployment/{dep}"], timeout_s=30)
            rb_rc, rb_out, rb_err = _run_cmd(
                ["kubectl", "-n", namespace, "rollout", "status", f"deployment/{dep}", f"--timeout={timeout_s}s"],
                timeout_s=timeout_s + 15,
            )
            rb_results.append(f"{dep}: {'restored' if rb_rc == 0 else rb_err or rb_out}")
        rollback = {
            "triggered": True,
            "target": ", ".join(f"deployment/{d}" for d in failed_deps),
            "reason": "Rollout readiness check failed/timed out",
            "recovery_action": f"Executed kubectl rollout undo on {', '.join(failed_deps)}",
            "status": "; ".join(rb_results),
        }

    smoke = run_smoke_checks(frontend_url, api_url)
    e2e_env = {**os.environ, "E2E_API_URL": api_url, "E2E_FRONTEND_URL": frontend_url, "E2E_TEST_REPORTS": "1"}
    e2e_script = str(Path(__file__).with_name("e2e_tests.py"))
    e2e_t0 = time.monotonic()
    e2e_proc = subprocess.run([sys.executable, e2e_script], env=e2e_env, capture_output=True, text=True, timeout=180)
    e2e_duration = round(time.monotonic() - e2e_t0, 1)

    error_logs: dict[str, list[str]] = {}
    for kind, name in REQUIRED_WORKLOADS:
        l_rc, l_out, _ = _run_cmd(["kubectl", "-n", namespace, "logs", f"{kind}/{name}", "--since=5m", "--tail=200"], timeout_s=20)
        if l_rc == 0 and l_out:
            errs = [ln for ln in l_out.splitlines() if re.search(r"\b(ERROR|CRITICAL|Traceback)\b", ln)]
            if errs:
                error_logs[name] = errs[-10:]

    return {
        "started_at_utc": started_at,
        "duration_seconds": round(time.monotonic() - t0, 1),
        "readiness_checks": readiness,
        "pods_json": pods_json,
        "smoke_checks": smoke,
        "e2e_result": {"exit_code": e2e_proc.returncode, "duration_seconds": e2e_duration, "output": f"{e2e_proc.stdout}\n{e2e_proc.stderr}".strip()},
        "error_logs": error_logs,
        "rollback": rollback,
    }
