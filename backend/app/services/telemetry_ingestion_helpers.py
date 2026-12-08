import hmac
from datetime import UTC, datetime
from typing import Any

from backend.app.core.exceptions import (
    StaleStateVersionError,
)
from backend.app.models.vehicle_state import create_vehicle_state_document
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_repository_helpers import _extract_connectivity
from backend.app.repositories.vehicle_state_repository import (
    VehicleStateRepository,
)
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.schemas.vehicle_state import compute_vehicle_state_hash
from backend.app.services.connectivity_service import ConnectivityService


def guard_non_monotonic_odometer(
    telemetry_repository: TelemetryRepository,
    vehicle_id: str,
    normalized_telemetry: TelemetryPayload,
) -> tuple[dict[str, Any] | None, TelemetryPayload, float | None]:
    """Ensure odometer_km never decreases across simulator restarts."""
    previous = telemetry_repository.get_latest_telemetry(vehicle_id)
    raw_odo = getattr(normalized_telemetry, "odometer_km", None)
    is_num = isinstance(raw_odo, (int, float)) and not isinstance(raw_odo, bool)
    adjusted = normalized_telemetry

    if isinstance(previous, dict) and is_num:
        prev_odo = previous.get("odometer_km")
        if isinstance(prev_odo, (int, float)) and not isinstance(prev_odo, bool):
            prev_raw = previous.get("raw_odometer_km")
            if not isinstance(prev_raw, (int, float)) or isinstance(prev_raw, bool):
                prev_raw = prev_odo
            if raw_odo < prev_odo or raw_odo < prev_raw:
                delta = raw_odo - prev_raw if raw_odo >= prev_raw else 0.0
                adjusted = normalized_telemetry.model_copy(
                    update={"odometer_km": round(float(prev_odo) + delta, 4)}
                )

    raw_to_store = raw_odo if is_num and raw_odo != adjusted.odometer_km else None
    return previous, adjusted, raw_to_store


def validate_telemetry_state_hash(telemetry: TelemetryPayload) -> None:
    """Validate incoming state_hash against the original unadjusted telemetry."""
    state_version = getattr(telemetry, "state_version", None)
    state_hash = getattr(telemetry, "state_hash", None)
    if state_version is None or state_hash is None:
        return

    state_data = telemetry.model_dump()
    state_data["updated_at"] = telemetry.timestamp
    expected_hash = compute_vehicle_state_hash(state_data)
    if not hmac.compare_digest(state_hash, expected_hash):
        raise ValueError("Telemetry state_hash does not match telemetry state")


def sync_vehicle_state_from_telemetry(
    vehicle_state_repository: VehicleStateRepository,
    telemetry: TelemetryPayload,
) -> str | None:
    """Update vehicle_states from adjusted telemetry if state_version is newer."""
    if getattr(telemetry, "state_version", None) is None:
        return None

    state_data = telemetry.model_dump()
    state_data["updated_at"] = telemetry.timestamp
    state_data["state_hash"] = compute_vehicle_state_hash(state_data)
    document = create_vehicle_state_document(state_data)

    try:
        _, status = vehicle_state_repository.upsert_state(document)
        return status
    except StaleStateVersionError:
        return "stale"


def save_telemetry_record(
    telemetry_repository: TelemetryRepository,
    adjusted: TelemetryPayload,
    raw_odo: float | None,
) -> tuple[dict[str, Any], bool]:
    """Persist telemetry idempotently, falling back for legacy mocks."""
    if callable(getattr(type(telemetry_repository), "save_telemetry_idempotent", None)):
        return telemetry_repository.save_telemetry_idempotent(
            adjusted, raw_odometer_km=raw_odo
        )
    saved = (
        telemetry_repository.save_telemetry(adjusted, raw_odometer_km=raw_odo)
        if raw_odo is not None
        else telemetry_repository.save_telemetry(adjusted)
    )
    return saved, True


def attach_connectivity(
    vehicle_id: str,
    telemetry: dict[str, Any],
    connectivity_service: ConnectivityService | None,
    vehicle_repository: VehicleRepository,
) -> dict[str, Any]:
    """Attach connectivity status and staleness metadata to a telemetry record."""
    conn_doc = (
        connectivity_service.get_vehicle_connectivity(vehicle_id)
        if connectivity_service is not None
        else vehicle_repository.get_active_vehicle_by_id(vehicle_id)
    )
    if connectivity_service is None and not isinstance(conn_doc, dict):
        return telemetry
    connectivity = _extract_connectivity(conn_doc or {}, datetime.now(UTC))
    return {
        **telemetry,
        "connectivity_status": connectivity["connectivity_status"],
        "is_stale": connectivity["is_stale"],
    }
