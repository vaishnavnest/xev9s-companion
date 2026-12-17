import json
import logging
import math
import os
import re
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import (
    ImmutableVehicleStateSnapshot,
    compute_state_hash,
)

logger = logging.getLogger(__name__)

_DEFAULT_BATTERY = 80.0
_DEFAULT_RANGE_KM = 300.0
_STATE_DIR_ENV = "SIMULATOR_STATE_DIR"


def _is_finite_non_negative(value: Any) -> bool:
    return not isinstance(value, bool) and isinstance(value, (int, float)) and math.isfinite(value) and value >= 0


def _valid_coords(lat: Any, lon: Any) -> tuple[float, float] | None:
    if isinstance(lat, bool) or isinstance(lon, bool) or not isinstance(lat, (int, float)) or not isinstance(lon, (int, float)):
        return None
    lat_f, lon_f = float(lat), float(lon)
    if math.isfinite(lat_f) and math.isfinite(lon_f) and -90 <= lat_f <= 90 and -180 <= lon_f <= 180:
        return lat_f, lon_f
    return None


def _parse_enum(enum_cls: Any, raw: Any, default: Any) -> tuple[Any, bool]:
    if isinstance(raw, enum_cls):
        return raw, False
    if isinstance(raw, str):
        try:
            return enum_cls(raw), False
        except ValueError:
            return default, True
    return default, raw is not None


def _parse_updated_at(raw: Any) -> datetime:
    if isinstance(raw, str):
        try:
            dt = datetime.fromisoformat(raw)
            return dt if dt.tzinfo is not None else dt.replace(tzinfo=UTC)
        except ValueError:
            pass
    return datetime.now(UTC)


def get_state_file_path(vehicle_id: str, state_dir: Path | str | None = None) -> Path:
    """Return the local persistence file path for a vehicle's simulator state."""
    base = Path(state_dir) if state_dir is not None else Path(os.getenv(_STATE_DIR_ENV) or (Path(__file__).resolve().parents[1] / ".state"))
    safe_id = re.sub(r"[^A-Za-z0-9_.-]", "_", vehicle_id.strip()) or "vehicle"
    return base / f"{safe_id}.json"


def load_persisted_state(vehicle_id: str, state_dir: Path | str | None = None) -> dict[str, Any] | None:
    """Load persisted simulator state for a vehicle if available and valid."""
    path = get_state_file_path(vehicle_id, state_dir=state_dir)
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, UnicodeDecodeError):
        logger.warning("Ignoring unreadable simulator state file %s", path)
        return None
    return data if isinstance(data, dict) else None


def save_persisted_state(
    state: Any,
    state_dir: Path | str | None = None,
) -> None:
    """Persist vehicle state atomically to the JSON outbox before FastAPI PUT."""
    if isinstance(state, ImmutableVehicleStateSnapshot):
        payload = state.to_dict()
        vehicle_id = state.vehicle_id
    elif isinstance(state, VehicleState):
        payload = {
            "vehicle_id": state.vehicle_id,
            "battery_percentage": round(float(state.battery_percentage), 4),
            "estimated_range_km": round(float(state.estimated_range_km), 4),
            "odometer_km": round(float(state.odometer_km), 4),
            "latitude": state.latitude,
            "longitude": state.longitude,
            "speed_kph": round(float(state.speed_kph), 4),
            "operating_state": state.operating_state.value,
            "is_locked": bool(state.is_locked),
            "charging_status": state.charging_status.value,
            "charging_power_kw": round(float(state.charging_power_kw), 4),
            "cabin_preconditioning_active": bool(state.cabin_preconditioning_active),
            "state_version": int(state.state_version),
            "updated_at": state.updated_at.isoformat(),
            "state_hash": compute_state_hash(state),
        }
        vehicle_id = state.vehicle_id
    else:
        return

    path = get_state_file_path(vehicle_id, state_dir=state_dir)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(".json.tmp")
        encoded = json.dumps(payload)
        with tmp_path.open("w", encoding="utf-8") as handle:
            handle.write(encoded)
            handle.flush()
            os.fsync(handle.fileno())
        tmp_path.replace(path)
    except OSError:
        logger.warning("Failed to persist simulator state to %s", path, exc_info=True)


def hydrate_vehicle_state(
    vehicle_id: str,
    default_battery: float = _DEFAULT_BATTERY,
    default_latitude: float | None = None,
    default_longitude: float | None = None,
    initial_battery_percentage: float | None = None,
    initial_lock_state: bool | None = None,
    state_dir: Path | str | None = None,
) -> VehicleState:
    """Build a VehicleState hydrated from persisted state with CLI overrides."""
    persisted = load_persisted_state(vehicle_id, state_dir=state_dir) or {}
    has_persisted = bool(persisted)
    changed = False

    raw_odo = persisted.get("odometer_km")
    odometer_km = float(raw_odo) if _is_finite_non_negative(raw_odo) else 0.0
    raw_bat = persisted.get("battery_percentage")
    persisted_bat = float(raw_bat) if _is_finite_non_negative(raw_bat) and raw_bat <= 100.0 else None

    if initial_battery_percentage is not None:
        battery_percentage = float(initial_battery_percentage)
        estimated_range_km = _DEFAULT_RANGE_KM * (battery_percentage / _DEFAULT_BATTERY)
        if persisted_bat is not None and round(battery_percentage, 4) != round(persisted_bat, 4):
            changed = True
    elif persisted_bat is not None:
        battery_percentage = persisted_bat
        raw_range = persisted.get("estimated_range_km")
        estimated_range_km = (
            float(raw_range) if _is_finite_non_negative(raw_range)
            else _DEFAULT_RANGE_KM * (battery_percentage / _DEFAULT_BATTERY)
        )
    else:
        battery_percentage = float(default_battery)
        estimated_range_km = _DEFAULT_RANGE_KM * (battery_percentage / _DEFAULT_BATTERY)

    persisted_lock = persisted.get("is_locked")
    if initial_lock_state is not None:
        is_locked = bool(initial_lock_state)
        if isinstance(persisted_lock, bool) and is_locked != persisted_lock:
            changed = True
    elif isinstance(persisted_lock, bool):
        is_locked = persisted_lock
    else:
        is_locked = True

    coords = _valid_coords(persisted.get("latitude"), persisted.get("longitude"))
    if coords is not None:
        latitude, longitude = coords
    else:
        latitude, longitude = default_latitude, default_longitude
        if has_persisted and latitude is not None and longitude is not None:
            changed = True

    op_state, op_bad = _parse_enum(OperatingState, persisted.get("operating_state"), OperatingState.PARKED)
    chg_status, chg_bad = _parse_enum(ChargingStatus, persisted.get("charging_status"), ChargingStatus.DISCONNECTED)
    changed = changed or (has_persisted and (op_bad or chg_bad))
    speed_kph = float(persisted["speed_kph"]) if _is_finite_non_negative(persisted.get("speed_kph")) else 0.0
    chg_power = float(persisted["charging_power_kw"]) if _is_finite_non_negative(persisted.get("charging_power_kw")) else 0.0
    raw_ver = persisted.get("state_version")
    state_version = raw_ver if isinstance(raw_ver, int) and not isinstance(raw_ver, bool) and raw_ver >= 0 else 0
    updated_at = _parse_updated_at(persisted.get("updated_at"))
    precond = bool(persisted.get("cabin_preconditioning_active", False))

    common_kw: dict[str, Any] = {
        "vehicle_id": vehicle_id, "battery_percentage": battery_percentage, "estimated_range_km": estimated_range_km,
        "odometer_km": odometer_km, "latitude": latitude, "longitude": longitude, "is_locked": is_locked,
        "cabin_preconditioning_active": precond, "updated_at": updated_at, "state_version": state_version,
    }
    try:
        state = VehicleState(**common_kw, speed_kph=speed_kph, operating_state=op_state, charging_status=chg_status, charging_power_kw=chg_power)
    except ValueError:
        changed = True
        state = VehicleState(**common_kw)

    if has_persisted and changed:
        state.state_version += 1
        state.updated_at = max(datetime.now(UTC), state.updated_at)
    return state
