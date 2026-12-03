"""Zero-dependency RFC 6455 WebSocket helper for E2E live telemetry verification."""

import base64
import hashlib
import json
import os
import socket
import struct
import time
import urllib.parse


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


def verify_websocket_live_telemetry(api_base_url: str, vehicle_id: str, token: str) -> None:
    """Verify real-time WebSocket telemetry stream (/ws/vehicles/{id})."""
    parsed = urllib.parse.urlparse(api_base_url)
    host = parsed.hostname or "localhost"
    port = parsed.port or 8000
    ws_key = base64.b64encode(os.urandom(16)).decode("ascii")
    path = f"/ws/vehicles/{vehicle_id}"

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
            if msg.get("vehicle_id") == vehicle_id and "battery_percentage" in msg:
                telemetry_msg = msg
                break
        assert telemetry_msg is not None, "Timed out waiting for WebSocket telemetry frame"
        print(
            f"[PASS] WebSocket Live Stream: battery={telemetry_msg['battery_percentage']}%, "
            f"state={telemetry_msg.get('operating_state')}"
        )
