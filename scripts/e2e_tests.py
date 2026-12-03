"""
End-to-End Integration Test Suite for XEV 9S Companion Platform.

Tests live interactions across MongoDB, Mosquitto MQTT, FastAPI Backend,
Vehicle Simulator, and Flutter Web (no mocks or static JSON responses).
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from uuid import uuid4

from e2e_ws import verify_websocket_live_telemetry

API_BASE_URL = os.getenv("E2E_API_URL", "http://localhost:8000").rstrip("/")
FRONTEND_URL = os.getenv("E2E_FRONTEND_URL", "http://localhost:8080").rstrip("/")
VEHICLE_ID = os.getenv("E2E_VEHICLE_ID", "XEV9S000007")
PAIRING_CODE = os.getenv("E2E_PAIRING_CODE", "E2E-PAIR-CODE-9007")
TOKEN_FILE = os.getenv("E2E_TOKEN_FILE", "")
REQUIRE_SCENARIO_DATA = os.getenv("E2E_REQUIRE_NONEMPTY_TRIPS") == "1"


def _request(
    method: str,
    url: str,
    payload: dict[str, Any] | None = None,
    token: str | None = None,
) -> tuple[int, Any]:
    """Perform an HTTP JSON request and return (status_code, parsed_body)."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"

    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)

    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = resp.read().decode("utf-8")
            body = json.loads(raw) if raw.startswith(("{", "[")) else raw
            return resp.status, body
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8")
        try:
            return err.code, json.loads(raw)
        except json.JSONDecodeError:
            return err.code, raw


def _request_bytes(url: str, token: str) -> tuple[int, bytes]:
    """Perform an authenticated GET request returning (status_code, raw_bytes)."""
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"}, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as err:
        return err.code, err.read()


def _wait_until(description: str, timeout_s: int, fn) -> Any:
    """Poll fn() until it returns a truthy result or raise TimeoutError."""
    deadline = time.time() + timeout_s
    last_err = None
    while time.time() < deadline:
        try:
            result = fn()
            if result:
                return result
        except Exception as exc:  # noqa: BLE001
            last_err = exc
        time.sleep(2)
    raise TimeoutError(f"Timed out waiting for: {description} (last_err={last_err})")


def _parse_utc(raw: Any) -> datetime | None:
    """Parse an ISO-8601 timestamp string into a UTC-aware datetime."""
    if not isinstance(raw, str) or not raw.strip():
        return None
    try:
        dt = datetime.fromisoformat(raw.strip())
    except ValueError:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=UTC)


def test_health_endpoints() -> None:
    """Verify Backend, Database, and optional Frontend Web health endpoints."""
    print("[E2E] Checking Backend & Database health...")
    code, body = _wait_until(
        "backend /health",
        30,
        lambda: (c, b) if (c := (res := _request("GET", f"{API_BASE_URL}/health"))[0]) == 200 and (b := res[1]) else None,
    )
    assert code == 200 and body
    db_code, db_body = _request("GET", f"{API_BASE_URL}/health/database")
    assert db_code == 200 and db_body.get("database") == "connected", db_body

    if FRONTEND_URL:
        fe_code, _ = _request("GET", f"{FRONTEND_URL}/healthz")
        assert fe_code == 200, f"Frontend /healthz returned {fe_code}"
        proxy_code, proxy_body = _request("GET", f"{FRONTEND_URL}/api/health")
        assert proxy_code == 200 and proxy_body, f"Frontend /api/health proxy returned {proxy_code}: {proxy_body}"
    print("[PASS] Health checks (Backend, MongoDB, Frontend Web & /api proxy)")


def authenticate_and_associate() -> str:
    """Register/login an E2E user and associate the target vehicle."""
    email = f"e2e-{int(time.time())}-{uuid4().hex[:8]}@example.com"
    password = "E2eTestPassword#2026"  # gitleaks:allow

    reg_code, reg_body = _request(
        "POST",
        f"{API_BASE_URL}/auth/register",
        {
            "email": email,
            "password": password,
            "confirm_password": password,
            "full_name": "E2E Test User",
        },
    )
    assert reg_code == 201, f"Register failed with {reg_code}: {reg_body}"

    login_code, login_body = _request(
        "POST",
        f"{API_BASE_URL}/auth/login",
        {"email": email, "password": password},
    )
    assert login_code == 200 and "access_token" in login_body, login_body
    token = login_body["access_token"]

    assoc_code, assoc_body = _request(
        "POST",
        f"{API_BASE_URL}/vehicles/associate",
        {"vehicle_id": VEHICLE_ID, "pairing_code": PAIRING_CODE},
        token=token,
    )
    assert assoc_code == 201, f"Vehicle association failed ({assoc_code}): {assoc_body}"
    vehicles = [v["vehicle_id"] for v in assoc_body.get("vehicles", [])]
    assert VEHICLE_ID in vehicles, assoc_body
    print(f"[PASS] Auth & Vehicle Association ({VEHICLE_ID})")
    return token


def test_1_telemetry_dashboard(token: str) -> dict[str, Any]:
    """Verify live simulator telemetry reaches Backend API (ignoring stale DB records)."""
    started_at = datetime.now(UTC)

    def _has_telemetry():
        code, body = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/telemetry/latest",
            token=token,
        )
        if code != 200 or not isinstance(body, dict) or "battery_percentage" not in body:
            return None
        ts = _parse_utc(body.get("timestamp"))
        if ts is None or ts < started_at:
            return None
        return body

    telemetry = _wait_until("fresh live simulator telemetry", 30, _has_telemetry)
    assert isinstance(telemetry.get("is_locked"), bool), telemetry
    assert telemetry.get("operating_state"), telemetry
    print(
        f"[PASS] E2E Test 1 (Telemetry/Dashboard): "
        f"battery={telemetry['battery_percentage']}%, state={telemetry.get('operating_state')}, "
        f"is_locked={telemetry.get('is_locked')}"
    )
    return telemetry


def _submit_and_wait_command(token: str, operation: str) -> dict[str, Any]:
    """Submit a remote command and wait for it to reach a terminal state."""
    code, cmd = _request(
        "POST",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/commands",
        {"operation": operation},
        token=token,
    )
    assert code == 202, f"Command submit failed ({code}): {cmd}"
    command_id = cmd["command_id"]

    def _command_finished():
        c_code, item = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/commands/{command_id}",
            token=token,
        )
        if c_code != 200 or not isinstance(item, dict):
            return None
        if item.get("status") in ("succeeded", "failed", "timed_out"):
            return item
        return None

    return _wait_until(f"remote {operation} command execution", 25, _command_finished)


def test_2_remote_command(token: str, telemetry: dict[str, Any]) -> bool:
    """Submit UNLOCK/LOCK command -> MQTT -> Simulator -> SUCCEEDED & telemetry updated.

    Returns True when the executed operation unlocked the vehicle.
    """
    initially_locked = bool(telemetry.get("is_locked"))
    operation = "unlock" if initially_locked else "lock"
    expected_locked = not initially_locked

    completed = _submit_and_wait_command(token, operation)
    assert completed.get("status") == "succeeded", (
        f"Command {operation} ended with {completed.get('status')}: {completed}"
    )

    def _telemetry_reflected():
        code, body = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/telemetry/latest",
            token=token,
        )
        if code == 200 and isinstance(body, dict) and body.get("is_locked") is expected_locked:
            return body
        return None

    _wait_until(f"telemetry is_locked={expected_locked}", 15, _telemetry_reflected)
    print(f"[PASS] E2E Test 2 (Remote Command): {operation} ({completed['command_id']}) -> succeeded")
    return operation == "unlock"


def test_3_charging_preferences_and_history(token: str) -> None:
    """Update charging target preferences, verify persistence, and check session history."""
    put_code, put_body = _request(
        "PUT",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/charging/preferences",
        {
            "target_percentage": 85.0,
            "schedule_enabled": False,
            "scheduled_days": [],
            "timezone": "Asia/Kolkata",
            "stop_charging_at_target": True,
        },
        token=token,
    )
    assert put_code == 200 and put_body.get("target_percentage") == 85.0, put_body

    get_code, get_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/charging",
        token=token,
    )
    assert get_code == 200 and get_body.get("target_percentage") == 85.0, get_body
    assert get_body.get("stop_charging_at_target") is True, get_body

    hist_code, hist_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/charging/sessions",
        token=token,
    )
    assert hist_code == 200 and isinstance(hist_body.get("sessions"), list), hist_body
    if REQUIRE_SCENARIO_DATA:
        sessions = hist_body["sessions"]
        assert len(sessions) >= 1, f"Expected >= 1 charging session, got: {hist_body}"
        assert any(s.get("status") == "completed" for s in sessions), (
            f"Expected a completed charging session, got: {sessions}"
        )
    print(f"[PASS] E2E Test 3 (Charging Preferences & {len(hist_body['sessions'])} Session(s))")


def test_4_trip_history_api(token: str) -> None:
    """Verify trip list, trip detail, and analytics summary APIs return valid data."""
    trip_code, trip_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/trips",
        token=token,
    )
    assert trip_code == 200 and isinstance(trip_body.get("trips"), list), trip_body

    analytics_code, analytics_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/analytics/summary?period=DAY",
        token=token,
    )
    assert analytics_code == 200 and isinstance(analytics_body, dict), analytics_body
    assert analytics_body.get("success") is True, analytics_body
    summary = analytics_body["data"]["summary"]
    assert "tripCount" in summary, analytics_body

    if REQUIRE_SCENARIO_DATA:
        trips = trip_body["trips"]
        assert len(trips) >= 1, f"Expected >= 1 completed trip, got: {trip_body}"
        assert summary["tripCount"] >= 1, f"Expected analytics tripCount >= 1, got: {analytics_body}"
        completed_trip = next((t for t in trips if t.get("status") == "completed"), None)
        assert completed_trip is not None, f"Expected a completed trip, got: {trips}"

        detail_code, detail_body = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/trips/{completed_trip['trip_id']}",
            token=token,
        )
        assert detail_code == 200 and detail_body.get("status") == "completed", detail_body
        assert len(detail_body.get("route", [])) >= 1, detail_body

    print(
        f"[PASS] E2E Test 4 (Trips & Analytics API): "
        f"{len(trip_body['trips'])} trip(s), summary tripCount={summary['tripCount']}"
    )


def test_location_api(token: str) -> None:
    """Verify latest vehicle location and online status."""
    loc_code, loc_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/location",
        token=token,
    )
    assert loc_code == 200 and loc_body.get("vehicle_id") == VEHICLE_ID, loc_body
    assert loc_body.get("connectivity_status") == "online", loc_body
    assert loc_body.get("is_current") is True, loc_body
    assert loc_body.get("latitude") is not None and loc_body.get("longitude") is not None, loc_body
    print(f"[PASS] Location API: lat={loc_body['latitude']}, lon={loc_body['longitude']}")


def test_notifications_and_history(token: str, expect_unlock_notification: bool) -> None:
    """Verify notifications listing, mark-as-read, and unified vehicle history."""
    if expect_unlock_notification:
        def _has_unlock_notif():
            code, body = _request(
                "GET",
                f"{API_BASE_URL}/notifications?vehicle_id={VEHICLE_ID}",
                token=token,
            )
            if code != 200 or not isinstance(body, dict):
                return None
            items = body.get("notifications", [])
            if any(item.get("event_type") == "vehicle_unlocked" for item in items):
                return body
            return None

        notif_body = _wait_until("vehicle_unlocked notification", 15, _has_unlock_notif)
    else:
        notif_code, notif_body = _request(
            "GET",
            f"{API_BASE_URL}/notifications?vehicle_id={VEHICLE_ID}",
            token=token,
        )
        assert notif_code == 200 and isinstance(notif_body.get("notifications"), list), notif_body

    notifications = notif_body["notifications"]
    if notifications:
        first_id = notifications[0]["notification_id"]
        read_code, read_body = _request(
            "PATCH",
            f"{API_BASE_URL}/notifications/{first_id}/read",
            token=token,
        )
        assert read_code == 200 and read_body.get("is_read") is True, read_body

    tel_code, tel_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/history?category=telemetry&page_size=5",
        token=token,
    )
    assert tel_code == 200 and len(tel_body.get("records", [])) >= 1, tel_body

    cmd_code, cmd_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/history?category=commands&page_size=5",
        token=token,
    )
    assert cmd_code == 200 and len(cmd_body.get("records", [])) >= 1, cmd_body

    print(
        f"[PASS] Notifications & History API: "
        f"{len(notifications)} notification(s), "
        f"{len(tel_body['records'])} telemetry & {len(cmd_body['records'])} command history record(s)"
    )


def test_report_generation_and_download(token: str) -> None:
    """Verify POST /reports -> SQS -> report-worker -> S3 -> GET /reports/{id}/download."""
    today = datetime.now(UTC).date().isoformat()
    create_code, report = _request(
        "POST",
        f"{API_BASE_URL}/reports",
        {
            "vehicle_id": VEHICLE_ID,
            "report_type": "trip",
            "format": "pdf",
            "from": today,
            "to": today,
        },
        token=token,
    )
    assert create_code == 202 and "report_id" in report, f"POST /reports failed ({create_code}): {report}"
    report_id = report["report_id"]

    def _report_completed():
        r_code, r_body = _request("GET", f"{API_BASE_URL}/reports/{report_id}", token=token)
        if r_code != 200:
            return None
        status = r_body.get("status")
        if status == "completed":
            return r_body
        if status == "failed":
            raise AssertionError(f"Report {report_id} failed: {r_body}")
        return None

    completed = _wait_until(f"report {report_id} completion", 45, _report_completed)
    dl_code, pdf_bytes = _request_bytes(f"{API_BASE_URL}/reports/{report_id}/download", token)
    assert dl_code == 200 and pdf_bytes.startswith(b"%PDF-"), f"Invalid PDF download ({dl_code}, {len(pdf_bytes)}B)"
    print(
        f"[PASS] AWS Simulation Report E2E: {report_id} -> {completed.get('object_key')} "
        f"({len(pdf_bytes)} bytes PDF)"
    )


def _wait_connectivity_state(token: str, expected_status: str, expected_event: str, timeout_s: int) -> None:
    """Wait for vehicle connectivity_status transition and corresponding notification."""
    last_state: dict[str, Any] = {}

    def _ready():
        loc_code, loc_body = _request("GET", f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/location", token=token)
        last_state["loc_code"] = loc_code
        last_state["connectivity_status"] = loc_body.get("connectivity_status") if isinstance(loc_body, dict) else loc_body
        if loc_code != 200 or last_state["connectivity_status"] != expected_status:
            return None
        n_code, n_body = _request("GET", f"{API_BASE_URL}/notifications?vehicle_id={VEHICLE_ID}", token=token)
        last_state["n_code"] = n_code
        if n_code != 200:
            return None
        events = [item.get("event_type") for item in n_body.get("notifications", [])]
        last_state["events"] = events
        return loc_body if expected_event in events else None

    try:
        _wait_until(f"connectivity={expected_status} & {expected_event}", timeout_s, _ready)
    except TimeoutError as exc:
        raise TimeoutError(f"{exc} (last_state={last_state})") from exc
    print(f"[PASS] E2E Test 5 (Connectivity): status={expected_status}, event={expected_event}")


def main() -> int:
    """Run full E2E suite or connectivity state assertions."""
    parser = argparse.ArgumentParser(description="XEV 9S E2E Integration Test Suite")
    parser.add_argument("--wait-offline", action="store_true", help="Assert vehicle becomes offline")
    parser.add_argument("--wait-online", action="store_true", help="Assert vehicle recovers online")
    args = parser.parse_args()

    if args.wait_offline or args.wait_online:
        assert TOKEN_FILE and Path(TOKEN_FILE).is_file(), "E2E_TOKEN_FILE is required for connectivity checks"
        token = Path(TOKEN_FILE).read_text(encoding="utf-8").strip()
        if args.wait_offline:
            _wait_connectivity_state(token, "offline", "connectivity_lost", 75)
        if args.wait_online:
            _wait_connectivity_state(token, "online", "connectivity_restored", 45)
        return 0

    test_health_endpoints()
    token = authenticate_and_associate()
    if TOKEN_FILE:
        Path(TOKEN_FILE).write_text(token, encoding="utf-8")

    telemetry = test_1_telemetry_dashboard(token)
    unlocked = test_2_remote_command(token, telemetry)
    test_3_charging_preferences_and_history(token)
    test_4_trip_history_api(token)
    test_location_api(token)
    test_notifications_and_history(token, expect_unlock_notification=unlocked)
    if os.getenv("E2E_TEST_REPORTS") == "1":
        test_report_generation_and_download(token)
    verify_websocket_live_telemetry(API_BASE_URL, VEHICLE_ID, token, label="Backend")
    if FRONTEND_URL:
        verify_websocket_live_telemetry(FRONTEND_URL, VEHICLE_ID, token, label="Frontend Nginx /ws/")
    print("\nAll E2E Integration Tests (HTTP + MQTT + WebSocket) PASSED!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
