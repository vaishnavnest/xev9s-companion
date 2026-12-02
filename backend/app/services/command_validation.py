from datetime import UTC, datetime, timedelta

from backend.app.core.command_config import VEHICLE_ONLINE_TIMEOUT_SECONDS
from backend.app.core.exceptions import VehicleOfflineError
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.services.connectivity_service import ConnectivityService


def _normalize_utc(timestamp: object, missing_msg: str, invalid_msg: str) -> datetime:
    if not isinstance(timestamp, datetime):
        raise VehicleOfflineError(invalid_msg if timestamp is not None else missing_msg)
    if timestamp.tzinfo is None or timestamp.utcoffset() is None:
        return timestamp.replace(tzinfo=UTC)
    return timestamp.astimezone(UTC)


def ensure_vehicle_online(
    telemetry_repository: TelemetryRepository,
    vehicle_id: str,
    connectivity_service: ConnectivityService | None = None,
) -> None:
    """Reject vehicles without sufficiently recent communication."""
    if connectivity_service is not None:
        conn = connectivity_service.get_vehicle_connectivity(vehicle_id)
        if conn is not None and conn.get("connectivity_status") is not None:
            if conn.get("connectivity_status") != "online":
                raise VehicleOfflineError("Vehicle is offline")
            ts = _normalize_utc(
                conn.get("last_communication_at"),
                "Vehicle has no recorded communication",
                "Vehicle communication timestamp is invalid",
            )
            age = datetime.now(UTC) - ts
            if age < timedelta(0):
                raise VehicleOfflineError("Vehicle communication timestamp is in the future")
            if age > timedelta(seconds=VEHICLE_ONLINE_TIMEOUT_SECONDS):
                raise VehicleOfflineError("Vehicle is offline because communication is stale")
            return

    telemetry = telemetry_repository.get_latest_telemetry(vehicle_id)

    if telemetry is None:
        raise VehicleOfflineError("Vehicle has no recorded telemetry")

    timestamp = _normalize_utc(
        telemetry.get("timestamp"),
        "Vehicle telemetry timestamp is invalid",
        "Vehicle telemetry timestamp is invalid",
    )
    age = datetime.now(UTC) - timestamp

    if age < timedelta(0):
        raise VehicleOfflineError("Vehicle telemetry timestamp is in the future")

    if age > timedelta(seconds=VEHICLE_ONLINE_TIMEOUT_SECONDS):
        raise VehicleOfflineError("Vehicle is offline because telemetry is stale")
