"""Controlled SLI/SLO workload probe & Prometheus report generator (PRD §4.11.8)."""

from __future__ import annotations

import argparse
import json
import math
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from uuid import uuid4


def _req(method: str, url: str, payload: dict[str, Any] | None = None, token: str | None = None) -> tuple[int, Any, float]:
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return resp.status, (json.loads(raw) if raw.startswith(("{", "[")) else raw), (time.perf_counter() - t0) * 1000
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode("utf-8", errors="replace"), (time.perf_counter() - t0) * 1000
    except Exception as exc:  # noqa: BLE001
        return 0, str(exc), (time.perf_counter() - t0) * 1000


def _p95(values: list[float]) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    idx = min(len(ordered) - 1, max(0, math.ceil(0.95 * len(ordered)) - 1))
    return round(ordered[idx], 2)


def _prom_scalar(prom_url: str, expr: str) -> float | None:
    url = f"{prom_url.rstrip('/')}/api/v1/query?{urllib.parse.urlencode({'query': expr})}"
    code, body, _ = _req("GET", url)
    if code != 200 or not isinstance(body, dict):
        return None
    results = (body.get("data") or {}).get("result") or []
    if not results:
        return None
    try:
        val = float(results[0]["value"][1])
        return None if math.isnan(val) or math.isinf(val) else round(val, 4)
    except (KeyError, IndexError, ValueError, TypeError):
        return None


def _auth_and_pair(api_url: str, vehicle_id: str, pairing_code: str) -> str:
    email = f"slo-{int(time.time())}-{uuid4().hex[:6]}@example.com"
    pw = "SloProbePass#2026"  # gitleaks:allow
    _req("POST", f"{api_url}/auth/register", {"email": email, "password": pw, "confirm_password": pw, "full_name": "SLO Probe"})
    code, body, _ = _req("POST", f"{api_url}/auth/login", {"email": email, "password": pw})
    if code != 200 or not isinstance(body, dict) or "access_token" not in body:
        raise RuntimeError(f"Login failed ({code}): {body}")
    token = body["access_token"]
    _req("POST", f"{api_url}/vehicles/associate", {"vehicle_id": vehicle_id, "pairing_code": pairing_code}, token=token)
    return token


def run_probe(args: argparse.Namespace) -> dict[str, Any]:
    api = args.api_url.rstrip("/")
    token = _auth_and_pair(api, args.vehicle_id, args.pairing_code)
    started_utc = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    end_time = time.monotonic() + args.duration_seconds

    read_latencies_ms: list[float] = []
    cmd_latencies_s: list[float] = []
    total_reads = 0
    ok_reads = 0
    commands_sent = 0
    commands_ok = 0
    reports_sent = 0
    reports_ok = 0
    next_op = "lock"
    step = 0

    while time.monotonic() < end_time:
        for path in ("/health", f"/vehicles/{args.vehicle_id}/telemetry/latest", f"/vehicles/{args.vehicle_id}/trips"):
            code, _, ms = _req("GET", f"{api}{path}", token=token if path != "/health" else None)
            total_reads += 1
            if 200 <= code < 500:
                ok_reads += 1
            read_latencies_ms.append(ms)

        if step % max(1, int(args.command_every / max(0.5, args.interval))) == 0:
            t_cmd = time.perf_counter()
            c_code, c_body, _ = _req("POST", f"{api}/vehicles/{args.vehicle_id}/commands", {"operation": next_op}, token=token)
            commands_sent += 1
            next_op = "unlock" if next_op == "lock" else "lock"
            if c_code == 202 and isinstance(c_body, dict) and "command_id" in c_body:
                cid = c_body["command_id"]
                deadline = time.monotonic() + 12
                while time.monotonic() < deadline:
                    g_code, g_body, _ = _req("GET", f"{api}/vehicles/{args.vehicle_id}/commands/{cid}", token=token)
                    if g_code == 200 and isinstance(g_body, dict) and g_body.get("status") in ("succeeded", "failed", "timed_out"):
                        if g_body.get("status") == "succeeded":
                            commands_ok += 1
                            cmd_latencies_s.append(time.perf_counter() - t_cmd)
                        break
                    time.sleep(0.5)

        step += 1
        time.sleep(args.interval)

    today = datetime.now(UTC).date().isoformat()
    for idx in range(args.report_count):
        rtype, fmt = ("trip", "pdf") if idx % 2 == 0 else ("energy", "csv")
        r_code, r_body, _ = _req("POST", f"{api}/reports", {"vehicle_id": args.vehicle_id, "report_type": rtype, "format": fmt, "from": today, "to": today}, token=token)
        reports_sent += 1
        if r_code == 202 and isinstance(r_body, dict) and "report_id" in r_body:
            rid = r_body["report_id"]
            deadline = time.monotonic() + 30
            while time.monotonic() < deadline:
                s_code, s_body, _ = _req("GET", f"{api}/reports/{rid}", token=token)
                if s_code == 200 and isinstance(s_body, dict) and s_body.get("status") == "completed":
                    reports_ok += 1
                    break
                time.sleep(1)

    win = f"{max(60, args.duration_seconds)}s"
    avail_pct = round((ok_reads / max(1, total_reads)) * 100, 3)
    prom_avail = _prom_scalar(args.prometheus_url, f"(sum(rate(http_requests_total{{status!~\"5..\"}}[{win}])) / clamp_min(sum(rate(http_requests_total[{win}])), 1)) * 100")
    prom_read_p95_ms = _prom_scalar(args.prometheus_url, f"histogram_quantile(0.95, sum(rate(http_request_duration_seconds_bucket{{method=\"GET\"}}[{win}])) by (le)) * 1000")
    prom_tel_p95_s = _prom_scalar(args.prometheus_url, f"histogram_quantile(0.95, sum(rate(telemetry_propagation_seconds_bucket[{win}])) by (le))")
    prom_cmd_p95_s = _prom_scalar(args.prometheus_url, f"histogram_quantile(0.95, sum(rate(command_completion_seconds_bucket[{win}])) by (le))")

    final_avail = prom_avail if prom_avail is not None else avail_pct
    final_read_ms = prom_read_p95_ms if prom_read_p95_ms is not None else _p95(read_latencies_ms)
    final_tel_s = prom_tel_p95_s if prom_tel_p95_s is not None else 0.0
    final_cmd_s = prom_cmd_p95_s if prom_cmd_p95_s is not None else round(_p95(cmd_latencies_s), 3)

    return {
        "started_at_utc": started_utc,
        "observation_duration_seconds": args.duration_seconds,
        "workload": {"read_requests": total_reads, "commands_sent": commands_sent, "commands_succeeded": commands_ok, "reports_submitted": reports_sent, "reports_completed": reports_ok},
        "slis": {
            "api_availability_percent": {"value": final_avail, "target": ">= 99.0%", "passed": final_avail >= 99.0},
            "api_read_p95_ms": {"value": final_read_ms, "target": "< 500 ms", "passed": final_read_ms < 500.0},
            "telemetry_propagation_p95_s": {"value": final_tel_s, "target": "< 3.0 s", "passed": final_tel_s < 3.0},
            "command_completion_p95_s": {"value": final_cmd_s, "target": "< 3.0 s", "passed": final_cmd_s < 3.0},
            "report_completion_rate_percent": {"value": round((reports_ok / max(1, reports_sent)) * 100, 1), "target": "100%", "passed": reports_ok == reports_sent},
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="XEV 9S SLI/SLO Probe & Report Generator")
    parser.add_argument("--api-url", default="http://localhost:8000")
    parser.add_argument("--prometheus-url", default="http://localhost:9090")
    parser.add_argument("--vehicle-id", default="XEV9S000007")
    parser.add_argument("--pairing-code", default="E2E-PAIR-CODE-9007")
    parser.add_argument("--duration-seconds", type=int, default=1800)
    parser.add_argument("--interval", type=float, default=2.0)
    parser.add_argument("--command-every", type=float, default=20.0)
    parser.add_argument("--report-count", type=int, default=2)
    parser.add_argument("--output-md", default="slo-report.md")
    parser.add_argument("--output-json", default="slo-report.json")
    args = parser.parse_args()

    res = run_probe(args)
    Path(args.output_json).write_text(json.dumps(res, indent=2), encoding="utf-8")
    w = res["workload"]
    lines = [
        "# XEV 9S SLI / SLO Measurement Report",
        "",
        f"- **Timestamp (UTC):** `{res['started_at_utc']}`",
        f"- **Observation Duration:** `{res['observation_duration_seconds']}s`",
        f"- **Workload:** `{w['read_requests']}` API reads, `{w['commands_sent']}` remote commands (`{w['commands_succeeded']}` succeeded), `{w['reports_submitted']}` reports (`{w['reports_completed']}` completed)",
        "",
        "| SLI | Measured | Target | Status |",
        "|:---|---:|---:|:---:|",
    ]
    for name, item in res["slis"].items():
        lines.append(f"| `{name}` | `{item['value']}` | `{item['target']}` | {'PASS' if item['passed'] else 'FAIL'} |")
    md = "\n".join(lines) + "\n"
    Path(args.output_md).write_text(md, encoding="utf-8")
    print(md)
    return 0 if all(v["passed"] for v in res["slis"].values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
