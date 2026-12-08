import logging
import os
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from simulator.vehicle.backend_client import (
    BackendClient,
    BackendUnavailableError,
    StateConflictError,
)
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator
from simulator.vehicle.state_persistence import (
    hydrate_vehicle_state,
    load_persisted_state,
    save_persisted_state,
)

logger = logging.getLogger(__name__)


def build_backend_client_from_env() -> tuple[BackendClient | None, str | None]:
    """Build BackendClient and secret from environment when configured."""
    base_url = (
        os.getenv("BACKEND_API_URL", "").strip()
        or os.getenv("SIMULATOR_API_URL", "").strip()
    )
    if not base_url:
        return None, None
    secret = os.getenv("SIMULATOR_AUTH_SECRET", "").strip() or None
    return BackendClient(base_url), secret


def _parse_enum(enum_cls: Any, raw: Any, default: Any) -> Any:
    if isinstance(raw, enum_cls):
        return raw
    if isinstance(raw, str):
        try:
            return enum_cls(raw)
        except ValueError:
            return default
    return default


def build_state_from_record(
    record: dict[str, Any],
    default_latitude: float | None = None,
    default_longitude: float | None = None,
) -> VehicleState:
    """Build a VehicleState from a backend or local JSON state record."""
    raw_updated = record.get("updated_at")
    if isinstance(raw_updated, str):
        updated_at = datetime.fromisoformat(raw_updated)
        if updated_at.tzinfo is None:
            updated_at = updated_at.replace(tzinfo=UTC)
    elif isinstance(raw_updated, datetime):
        updated_at = (
            raw_updated if raw_updated.tzinfo is not None else raw_updated.replace(tzinfo=UTC)
        )
    else:
        updated_at = datetime.now(UTC)

    lat = record.get("latitude")
    lon = record.get("longitude")
    if lat is None or lon is None:
        lat, lon = default_latitude, default_longitude

    return VehicleState(
        vehicle_id=str(record["vehicle_id"]),
        battery_percentage=float(record.get("battery_percentage", 80.0)),
        estimated_range_km=float(record.get("estimated_range_km", 300.0)),
        odometer_km=float(record.get("odometer_km", 0.0)),
        latitude=lat,
        longitude=lon,
        speed_kph=float(record.get("speed_kph", 0.0)),
        operating_state=_parse_enum(
            OperatingState, record.get("operating_state"), OperatingState.PARKED
        ),
        is_locked=bool(record.get("is_locked", True)),
        charging_status=_parse_enum(
            ChargingStatus, record.get("charging_status"), ChargingStatus.DISCONNECTED
        ),
        charging_power_kw=float(record.get("charging_power_kw", 0.0)),
        cabin_preconditioning_active=bool(
            record.get("cabin_preconditioning_active", False)
        ),
        updated_at=updated_at,
        state_version=int(record.get("state_version", 0)),
    )


def persist_state_snapshot(
    coordinator: StateCoordinator,
    backend_client: BackendClient | None = None,
    token: str | None = None,
    state_dir: Path | str | None = None,
) -> bool:
    """Write local JSON outbox atomically first, then attempt FastAPI PUT."""
    if not isinstance(coordinator.state, VehicleState):
        return True
    snapshot = coordinator.snapshot()
    save_persisted_state(snapshot, state_dir=state_dir)
    if backend_client is None or token is None:
        return True
    try:
        backend_client.put_vehicle_state(snapshot.vehicle_id, snapshot, token)
        return True
    except (BackendUnavailableError, StateConflictError) as exc:
        logger.warning("FastAPI state PUT deferred/failed: %s", exc)
        return False


def restore_and_normalize_state(
    vehicle_id: str,
    backend_client: BackendClient | None = None,
    simulator_secret: str | None = None,
    default_battery: float = 80.0,
    default_latitude: float | None = None,
    default_longitude: float | None = None,
    initial_battery_percentage: float | None = None,
    initial_lock_state: bool | None = None,
    state_dir: Path | str | None = None,
) -> tuple[VehicleState, StateCoordinator, str | None]:
    """Authenticate, restore state from FastAPI/outbox, normalize, and persist."""
    if backend_client is None:
        state = hydrate_vehicle_state(
            vehicle_id=vehicle_id,
            default_battery=default_battery,
            default_latitude=default_latitude,
            default_longitude=default_longitude,
            initial_battery_percentage=initial_battery_percentage,
            initial_lock_state=initial_lock_state,
            state_dir=state_dir,
        )
        coordinator = StateCoordinator(state)
        coordinator.normalize_transient_state()
        save_persisted_state(coordinator.snapshot(), state_dir=state_dir)
        return state, coordinator, None

    if not simulator_secret:
        raise ValueError("SIMULATOR_AUTH_SECRET is required when backend persistence is enabled")

    token = backend_client.authenticate(vehicle_id, simulator_secret)
    remote_state = backend_client.get_vehicle_state(vehicle_id, token)
    local_state = load_persisted_state(vehicle_id, state_dir=state_dir)

    local_version = (
        int(local_state["state_version"])
        if isinstance(local_state, dict)
        and isinstance(local_state.get("state_version"), int)
        and not isinstance(local_state.get("state_version"), bool)
        else -1
    )

    must_persist = False
    if remote_state is None:
        state = hydrate_vehicle_state(
            vehicle_id=vehicle_id,
            default_battery=default_battery,
            default_latitude=default_latitude,
            default_longitude=default_longitude,
            initial_battery_percentage=initial_battery_percentage,
            initial_lock_state=initial_lock_state,
            state_dir=state_dir,
        )
        must_persist = True
    else:
        remote_version = int(remote_state.get("state_version", 0))
        if local_state is not None and local_version > remote_version:
            state = build_state_from_record(
                local_state, default_latitude=default_latitude, default_longitude=default_longitude
            )
            must_persist = True
        else:
            state = build_state_from_record(
                remote_state, default_latitude=default_latitude, default_longitude=default_longitude
            )

    coordinator = StateCoordinator(state)
    if coordinator.normalize_transient_state():
        must_persist = True

    if must_persist:
        snapshot = coordinator.snapshot()
        save_persisted_state(snapshot, state_dir=state_dir)
        backend_client.put_vehicle_state(vehicle_id, snapshot, token)
    else:
        snapshot = coordinator.snapshot()
        local_hash = local_state.get("state_hash") if isinstance(local_state, dict) else None
        if local_version != snapshot.state_version or local_hash != snapshot.state_hash:
            save_persisted_state(snapshot, state_dir=state_dir)

    return state, coordinator, token
