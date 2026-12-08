"""Unit tests for post-deployment verification modules (PRD §4.10)."""

from __future__ import annotations

import argparse
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import deploy_report as dr
import verify_aws_sim as vas
import verify_k8s as vk


def _args(**overrides) -> argparse.Namespace:
    base = {
        "release_version": "v1.0.0",
        "target_environment": "kind-local",
        "target_type": "kubernetes",
        "namespace": "xev9s",
        "overlay": "infrastructure/k8s/overlays/kind",
        "max_restarts": 0,
    }
    base.update(overrides)
    return argparse.Namespace(**base)


def _pods(ready: bool = True, restarts: int = 0) -> dict:
    state = {"running": {}} if ready else {"waiting": {"reason": "ImagePullBackOff", "message": "not found"}}
    cs = {"ready": ready, "restartCount": restarts, "image": "xev9s-backend:1.0.0", "imageID": "sha256:abc123", "state": state}
    return {"items": [{"metadata": {"name": "backend-0", "labels": {"app": "backend"}}, "status": {"phase": "Running" if ready else "Pending", "containerStatuses": [cs]}}]}


def _e2e_ok() -> str:
    return "\n".join(
        [
            "[PASS] Health checks (Backend, MongoDB, Frontend Web & /api proxy)",
            "[PASS] Auth & Vehicle Association (XEV9S000007)",
            "[PASS] E2E Test 1 (Telemetry/Dashboard): battery=80%",
            "[PASS] E2E Test 2 (Remote Command): unlock -> succeeded",
            "[PASS] E2E Test 3 (Charging Preferences & 1 Session(s))",
            "[PASS] E2E Test 4 (Trips & Analytics API): 1 trip(s)",
            "[PASS] Location API: lat=12.9716, lon=77.5946",
            "[PASS] Notifications & History API: 1 notification(s)",
            "[PASS] AWS Simulation Report E2E: rep_123 -> reports/rep_123.pdf",
            "[PASS] WebSocket Live Stream (Frontend Nginx /ws/): battery=80%",
        ]
    )


class VerifyDeploymentTests(unittest.TestCase):
    def test_k8s_success_report(self) -> None:
        data = {
            "started_at_utc": "2026-12-07T17:00:00Z",
            "duration_seconds": 25.0,
            "readiness_checks": [{"workload": "deployment/backend", "passed": True, "detail": "rolled out"}],
            "smoke_checks": {
                "frontend_healthz": {"passed": True, "status_code": 200, "detail": "OK"},
                "backend_health": {"passed": True, "status_code": 200, "detail": "healthy"},
                "database_connectivity": {"passed": True, "status_code": 200, "detail": "connected"},
            },
            "e2e_result": {"exit_code": 0, "duration_seconds": 18.0, "output": _e2e_ok()},
            "error_logs": {},
            "rollback": {"triggered": False, "status": "not_needed", "recovery_action": "None"},
        }
        report = dr.build_report_data(_args(), vk.parse_pods_snapshot(_pods(ready=True)), data)
        self.assertEqual(report["outcome"], "SUCCESS")
        self.assertIn("`sha256:abc123`", dr.render_markdown(report))

    def test_k8s_failed_report_with_rollback(self) -> None:
        data = {
            "started_at_utc": "2026-12-07T17:05:00Z",
            "duration_seconds": 30.0,
            "readiness_checks": [{"workload": "deployment/backend", "passed": False, "detail": "line1\nline2"}],
            "smoke_checks": {
                "frontend_healthz": {"passed": True, "status_code": 200, "detail": "OK"},
                "backend_health": {"passed": False, "status_code": 503, "detail": "unhealthy"},
                "database_connectivity": {"passed": True, "status_code": 200, "detail": "connected"},
            },
            "e2e_result": {"exit_code": 1, "duration_seconds": 0.0, "output": "Skipped"},
            "error_logs": {"backend": ["ERROR: failed"]},
            "rollback": {"triggered": True, "recovery_action": "Executed kubectl rollout undo on backend", "status": "restored"},
        }
        report = dr.build_report_data(_args(release_version="v1.0.1-bad"), vk.parse_pods_snapshot(_pods(ready=False)), data)
        self.assertEqual(report["outcome"], "FAILED")
        md = dr.render_markdown(report)
        self.assertIn("Executed kubectl rollout undo on backend", md)
        self.assertIn("line1 line2", md)

    def test_aws_simulation_compose_parsing(self) -> None:
        inspect = [
            {
                "Name": f"/{cname}",
                "RestartCount": 0,
                "Image": "sha256:deadbeef",
                "ImageRepoDigests": [f"{cname}@sha256:1111"],
                "Config": {"Image": f"{cname}:latest"},
                "State": {"Running": cname != "xev9s-report-worker", "Status": "running" if cname != "xev9s-report-worker" else "exited", "Health": {"Status": "healthy"}},
            }
            for _, cname in vas.COMPOSE_CONTAINERS
        ]
        workloads = vas.parse_compose_containers(inspect)
        self.assertEqual(len(workloads), 7)
        worker = next(w for w in workloads if w["app"] == "report-worker")
        self.assertFalse(worker["ready"])


if __name__ == "__main__":
    unittest.main()
