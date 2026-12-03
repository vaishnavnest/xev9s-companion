"""
End-to-End Integration Test Suite for XEV 9S Companion Platform.

Tests live interactions across MongoDB, Mosquitto MQTT, FastAPI Backend,
Vehicle Simulator, and Flutter Web (no mocks or static JSON responses).
"""

import base64
import hashlib
import json
import os
import socket
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import UTC, datetime
from typing import Any

API_BASE_URL = os.getenv("E2E_API_URL", "http://localhost:8000").rstrip("/")
FRONTEND_URL = os.getenv("E2E_FRONTEND_URL", "http://localhost:8080").rstrip("/")
VEHICLE_ID = os.getenv("E2E_VEHICLE_ID", "XEV9S000007")
PAIRING_CODE = os.getenv("E2E_PAIRING_CODE", "E2E-PAIR-CODE-9007")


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


def _check_health_ready():
    code, body = _request("GET", f"{API_BASE_URL}/health")
    return (code, body) if code == 200 else None


def test_health_endpoints() -> None:
    """Verify Backend, Database, and optional Frontend Web health endpoints."""
    print("[E2E] Checking Backend & Database health...")
    code, body = _wait_until("backend /health", 45, _check_health_ready)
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
    email = f"e2e-{int(time.time())}@example.com"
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


def _parse_utc(raw: Any) -> datetime | None:
    """Parse an ISO-8601 timestamp string into a UTC-aware datetime."""
    if not isinstance(raw, str) or not raw.strip():
        return None
    try:
        dt = datetime.fromisoformat(raw.strip())
    except ValueError:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=UTC)


def test_1_telemetry_dashboard(token: str) -> dict[str, Any]:
    """Verify live simulator telemetry reaches Backend API (ignoring stale DB records)."""
    started_at = datetime.now(UTC)

    def _has_telemetry():
        code, body = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/telemetry/latest",
            token=token,
        )
        if code != 200 or "battery_percentage" not in body:
            return None
        ts = _parse_utc(body.get("timestamp"))
        if ts is None or ts < started_at:
            return None
        return body

    telemetry = _wait_until("fresh live simulator telemetry", 30, _has_telemetry)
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

    terminal_item: dict[str, Any] | None = None

    def _command_finished():
        nonlocal terminal_item
        c_code, cmds = _request(
            "GET",
            f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/commands",
            token=token,
        )
        if c_code != 200:
            return None
        for item in cmds:
            if item.get("command_id") == command_id:
                status = item.get("status")
                if status in ("succeeded", "failed", "timed_out"):
                    terminal_item = item
                    return item
        return None

    _wait_until(f"remote {operation} command execution", 25, _command_finished)
    assert terminal_item is not None
    return terminal_item


def test_2_remote_command(token: str, telemetry: dict[str, Any]) -> None:
    """Submit UNLOCK/LOCK command -> MQTT -> Simulator -> SUCCEEDED."""
    operation = "unlock" if telemetry.get("is_locked") else "lock"
    completed = _submit_and_wait_command(token, operation)

    if completed.get("status") == "failed":
        reason = str(completed.get("failure_reason", "")).lower()
        if "already" in reason:
            operation = "lock" if operation == "unlock" else "unlock"
            completed = _submit_and_wait_command(token, operation)

    assert completed.get("status") == "succeeded", (
        f"Command {operation} ended with {completed.get('status')}: {completed}"
    )
    print(f"[PASS] E2E Test 2 (Remote Command): {operation} ({completed['command_id']}) -> succeeded")


def test_3_charging_preferences_and_history(token: str) -> None:
    """Update charging target preferences & verify charging history API."""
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
    assert put_code == 200 and put_body["target_percentage"] == 85.0, put_body

    hist_code, hist_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/charging/sessions",
        token=token,
    )
    assert hist_code == 200 and "sessions" in hist_body, hist_body
    print("[PASS] E2E Test 3 (Charging Preferences & Session History API)")


def test_4_trip_history_api(token: str) -> None:
    """Verify trip history and analytics summary APIs return valid data."""
    trip_code, trip_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/trips",
        token=token,
    )
    assert trip_code == 200 and "trips" in trip_body, trip_body

    analytics_code, analytics_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/analytics/summary?period=DAY",
        token=token,
    )
    assert analytics_code == 200 and isinstance(analytics_body, dict), analytics_body
    data = analytics_body.get("data") if "data" in analytics_body else analytics_body
    assert isinstance(data, dict) and "summary" in data, analytics_body
    summary = data["summary"]
    assert "tripCount" in summary, analytics_body
    print(
        f"[PASS] E2E Test 4 (Trips & Analytics API): "
        f"{len(trip_body['trips'])} trip(s), summary tripCount={summary['tripCount']}"
    )


def test_location_api(token: str) -> None:
    """Verify latest vehicle location endpoint."""
    loc_code, loc_body = _request(
        "GET",
        f"{API_BASE_URL}/vehicles/{VEHICLE_ID}/location",
        token=token,
    )
    assert loc_code == 200 and loc_body.get("vehicle_id") == VEHICLE_ID, loc_body
    print(f"[PASS] Location API: lat={loc_body.get('latitude')}, lon={loc_body.get('longitude')}")


def _ws_send_text(sock: socket.socket, text: str) -> None:
    """Send a masked RFC 6455 WebSocket text frame."""
    payload = text.encode("utf-8")
    mask = os.urandom(4)
    length = len(payload)
    header = bytearray([0x81])
    if length < 126:
        header.append(0x80 | length)
    elif length < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack("!H", length))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack("!Q", length))
    header.extend(mask)
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    sock.sendall(bytes(header) + masked)


def _ws_read_text(sock: socket.socket) -> str:
    """Read a single unmasked server RFC 6455 WebSocket text frame."""
    first2 = sock.recv(2)
    if len(first2) < 2:
        raise EOFError("WebSocket closed before frame header")
    length = first2[1] & 0x7F
    if length == 126:
        length = struct.unpack("!H", sock.recv(2))[0]
    elif length == 127:
        length = struct.unpack("!Q", sock.recv(8))[0]
    data = bytearray()
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            raise EOFError("WebSocket closed mid-frame")
        data.extend(chunk)
    return data.decode("utf-8")


def test_websocket_live_telemetry(token: str) -> None:
    """Verify real-time WebSocket telemetry stream (/ws/vehicles/{id})."""
    parsed = urllib.parse.urlparse(API_BASE_URL)
    host = parsed.hostname or "localhost"
    port = parsed.port or 8000
    ws_key = base64.b64encode(os.urandom(16)).decode("ascii")
    path = f"/ws/vehicles/{VEHICLE_ID}"

    with socket.create_connection((host, port), timeout=15) as sock:
        handshake = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {ws_key}\r\n"
            "Sec-WebSocket-Version: 13\r\n\r\n"
        )
        sock.sendall(handshake.encode("ascii"))
        resp_buf = b""
        while b"\r\n\r\n" not in resp_buf:
            resp_buf += sock.recv(1024)
        status_line = resp_buf.split(b"\r\n", 1)[0].decode("ascii")
        assert "101" in status_line, f"WebSocket handshake failed: {status_line}"

        expected_accept = base64.b64encode(
            hashlib.sha1(f"{ws_key}258EAFA5-E914-47DA-95CA-C5AB0DC85B11".encode()).digest()
        ).decode("ascii")
        assert expected_accept in resp_buf.decode("ascii", errors="ignore")

        _ws_send_text(sock, json.dumps({"token": token}))
        deadline = time.time() + 15
        telemetry_msg = None
        while time.time() < deadline:
            msg = json.loads(_ws_read_text(sock))
            if msg.get("vehicle_id") == VEHICLE_ID and "battery_percentage" in msg:
                telemetry_msg = msg
                break
        assert telemetry_msg is not None, "Timed out waiting for WebSocket telemetry frame"
        print(
            f"[PASS] WebSocket Live Stream: battery={telemetry_msg['battery_percentage']}%, "
            f"state={telemetry_msg.get('operating_state')}"
        )


def main() -> int:
    test_health_endpoints()
    token = authenticate_and_associate()
    telemetry = test_1_telemetry_dashboard(token)
    test_2_remote_command(token, telemetry)
    test_3_charging_preferences_and_history(token)
    test_4_trip_history_api(token)
    test_location_api(token)
    test_websocket_live_telemetry(token)
    print("\nAll E2E Integration Tests (HTTP + MQTT + WebSocket) PASSED!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
