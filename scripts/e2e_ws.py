"""Zero-dependency RFC 6455 WebSocket helper for E2E live telemetry verification."""

import base64
import hashlib
import json
import os
import socket
import struct
import time
import urllib.parse


def _recv_exact(sock: socket.socket, size: int) -> bytes:
    """Read exactly size bytes from a socket or raise EOFError."""
    data = bytearray()
    while len(data) < size:
        chunk = sock.recv(size - len(data))
        if not chunk:
            raise EOFError("WebSocket closed mid-frame")
        data.extend(chunk)
    return bytes(data)


def _ws_send_frame(sock: socket.socket, opcode: int, payload: bytes) -> None:
    """Send a masked RFC 6455 WebSocket frame."""
    mask = os.urandom(4)
    length = len(payload)
    header = bytearray([0x80 | (opcode & 0x0F)])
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
    """Read a complete server text message, handling control and fragmented frames."""
    chunks = bytearray()
    while True:
        first2 = _recv_exact(sock, 2)
        fin = (first2[0] & 0x80) != 0
        opcode = first2[0] & 0x0F
        length = first2[1] & 0x7F
        if length == 126:
            length = struct.unpack("!H", _recv_exact(sock, 2))[0]
        elif length == 127:
            length = struct.unpack("!Q", _recv_exact(sock, 8))[0]
        payload = _recv_exact(sock, length)

        if opcode == 0x8:
            raise EOFError("WebSocket closed by server")
        if opcode == 0x9:
            _ws_send_frame(sock, 0xA, payload)
            continue
        if opcode == 0xA:
            continue

        chunks.extend(payload)
        if fin:
            return chunks.decode("utf-8")


def verify_websocket_live_telemetry(
    base_url: str,
    vehicle_id: str,
    token: str,
    label: str = "Backend",
) -> None:
    """Verify real-time WebSocket telemetry stream (/ws/vehicles/{id})."""
    parsed = urllib.parse.urlparse(base_url)
    host = parsed.hostname or "localhost"
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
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
            chunk = sock.recv(1024)
            if not chunk:
                raise EOFError(f"WebSocket handshake closed early ({label})")
            resp_buf += chunk
        status_line = resp_buf.split(b"\r\n", 1)[0].decode("ascii")
        assert "101" in status_line, f"WebSocket handshake failed ({label}): {status_line}"

        expected_accept = base64.b64encode(
            hashlib.sha1(f"{ws_key}258EAFA5-E914-47DA-95CA-C5AB0DC85B11".encode()).digest()
        ).decode("ascii")
        assert expected_accept in resp_buf.decode("ascii", errors="ignore")

        _ws_send_frame(sock, 0x1, json.dumps({"token": token}).encode("utf-8"))
        deadline = time.time() + 15
        telemetry_msg = None
        while time.time() < deadline:
            sock.settimeout(max(0.5, deadline - time.time()))
            msg = json.loads(_ws_read_text(sock))
            if msg.get("vehicle_id") == vehicle_id and "battery_percentage" in msg:
                telemetry_msg = msg
                break
        assert telemetry_msg is not None, f"Timed out waiting for WebSocket telemetry frame ({label})"
        print(
            f"[PASS] WebSocket Live Stream ({label}): battery={telemetry_msg['battery_percentage']}%, "
            f"state={telemetry_msg.get('operating_state')}"
        )
