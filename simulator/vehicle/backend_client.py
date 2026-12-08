import http.client
import json
from typing import Any
from urllib.parse import urlsplit

from simulator.vehicle.state_coordinator import ImmutableVehicleStateSnapshot


class BackendUnavailableError(RuntimeError):
    """Raised when FastAPI is unreachable or returns a 5xx/unexpected error."""


class BackendAuthError(RuntimeError):
    """Raised when simulator authentication with FastAPI fails."""


class VehicleInactiveError(RuntimeError):
    """Raised when FastAPI rejects the vehicle as inactive or unauthorized."""


class StateConflictError(RuntimeError):
    """Raised when FastAPI returns 409 Conflict for a vehicle state PUT."""


class BackendClient:
    """HTTP client for simulator authentication and vehicle-state persistence."""

    def __init__(self, base_url: str, timeout: float = 10.0) -> None:
        normalized = base_url.strip().rstrip("/")
        if not normalized:
            raise ValueError("Backend base_url cannot be empty")
        parsed = urlsplit(normalized)
        if parsed.scheme not in ("http", "https") or not parsed.hostname:
            raise ValueError("Backend base_url must be a valid http or https URL")
        self.base_url = normalized
        self._scheme = parsed.scheme
        self._host = parsed.hostname
        self._port = parsed.port
        self._base_path = parsed.path.rstrip("/")
        self.timeout = timeout

    def _request_json(
        self,
        method: str,
        path: str,
        payload: dict[str, Any] | None = None,
        token: str | None = None,
    ) -> tuple[int, dict[str, Any]]:
        full_path = f"{self._base_path}{path}"
        headers = {"Accept": "application/json"}
        body_bytes: bytes | None = None
        if payload is not None:
            body_bytes = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"
        if token is not None:
            headers["Authorization"] = f"Bearer {token}"

        conn_cls = (
            http.client.HTTPSConnection
            if self._scheme == "https"
            else http.client.HTTPConnection
        )
        conn = conn_cls(self._host, self._port, timeout=self.timeout)
        try:
            conn.request(method, full_path, body=body_bytes, headers=headers)
            resp = conn.getresponse()
            raw = resp.read().decode("utf-8", errors="replace")
            try:
                body = json.loads(raw) if raw else {}
            except json.JSONDecodeError:
                body = {"detail": raw}
            return resp.status, body
        except (http.client.HTTPException, TimeoutError, OSError) as exc:
            raise BackendUnavailableError(
                f"Backend request {method} {path} failed: {exc}"
            ) from exc
        finally:
            conn.close()

    def authenticate(self, vehicle_id: str, simulator_secret: str) -> str:
        """Authenticate simulator and return a vehicle-scoped bearer token."""
        status, body = self._request_json(
            "POST",
            "/auth/simulator/token",
            payload={"vehicle_id": vehicle_id, "simulator_secret": simulator_secret},
        )
        if status == 200 and isinstance(body.get("access_token"), str):
            return body["access_token"]
        if status == 401:
            raise BackendAuthError("Simulator authentication failed (401)")
        if status == 403:
            raise VehicleInactiveError("Vehicle is not registered or active (403)")
        raise BackendUnavailableError(
            f"Unexpected auth response status={status}: {body}"
        )

    def get_vehicle_state(self, vehicle_id: str, token: str) -> dict[str, Any] | None:
        """Retrieve persisted state, returning None only on exact VEHICLE_STATE_NOT_FOUND."""
        status, body = self._request_json(
            "GET", f"/vehicles/{vehicle_id}/state", token=token
        )
        if status == 200:
            return body
        if status == 404:
            error = body.get("error") if isinstance(body, dict) else None
            if isinstance(error, dict) and error.get("code") == "VEHICLE_STATE_NOT_FOUND":
                return None
            raise BackendUnavailableError(f"Unexpected 404 response: {body}")
        if status == 401:
            raise BackendAuthError("Simulator token rejected (401)")
        if status == 403:
            raise VehicleInactiveError("Vehicle inactive or unauthorized (403)")
        raise BackendUnavailableError(
            f"Unexpected GET state status={status}: {body}"
        )

    def put_vehicle_state(
        self,
        vehicle_id: str,
        snapshot: ImmutableVehicleStateSnapshot,
        token: str,
    ) -> dict[str, Any]:
        """Persist a state snapshot to FastAPI."""
        status, body = self._request_json(
            "PUT",
            f"/vehicles/{vehicle_id}/state",
            payload=snapshot.to_dict(),
            token=token,
        )
        if status == 200:
            return body
        if status == 409:
            raise StateConflictError(f"State conflict (409): {body}")
        if status == 401:
            raise BackendAuthError("Simulator token rejected (401)")
        if status == 403:
            raise VehicleInactiveError("Vehicle inactive or unauthorized (403)")
        raise BackendUnavailableError(
            f"Unexpected PUT state status={status}: {body}"
        )
