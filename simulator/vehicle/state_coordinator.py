import hashlib
import json
from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime
from threading import RLock
from typing import Any, TypeVar

from simulator.vehicle.state import (
    ChargingStatus,
    OperatingState,
    VehicleState,
)

T = TypeVar("T")


def compute_state_hash(state: VehicleState | dict[str, Any]) -> str:
    """Compute a deterministic SHA-256 hash over durable vehicle state fields."""
    if isinstance(state, VehicleState):
        canonical = {
            "vehicle_id": state.vehicle_id.strip(),
            "battery_percentage": round(float(state.battery_percentage), 4),
            "estimated_range_km": round(float(state.estimated_range_km), 4),
            "odometer_km": round(float(state.odometer_km), 4),
            "latitude": (
                round(float(state.latitude), 6) if state.latitude is not None else None
            ),
            "longitude": (
                round(float(state.longitude), 6)
                if state.longitude is not None
                else None
            ),
            "speed_kph": round(float(state.speed_kph), 4),
            "operating_state": state.operating_state.value,
            "is_locked": bool(state.is_locked),
            "charging_status": state.charging_status.value,
            "charging_power_kw": round(float(state.charging_power_kw), 4),
            "cabin_preconditioning_active": bool(state.cabin_preconditioning_active),
            "state_version": int(state.state_version),
        }
    else:
        canonical = {
            "vehicle_id": str(state["vehicle_id"]).strip(),
            "battery_percentage": round(float(state["battery_percentage"]), 4),
            "estimated_range_km": round(float(state["estimated_range_km"]), 4),
            "odometer_km": round(float(state["odometer_km"]), 4),
            "latitude": (
                round(float(state["latitude"]), 6)
                if state.get("latitude") is not None
                else None
            ),
            "longitude": (
                round(float(state["longitude"]), 6)
                if state.get("longitude") is not None
                else None
            ),
            "speed_kph": round(float(state["speed_kph"]), 4),
            "operating_state": str(state["operating_state"]),
            "is_locked": bool(state["is_locked"]),
            "charging_status": str(state["charging_status"]),
            "charging_power_kw": round(float(state["charging_power_kw"]), 4),
            "cabin_preconditioning_active": bool(
                state["cabin_preconditioning_active"]
            ),
            "state_version": int(state["state_version"]),
        }
    encoded = json.dumps(canonical, sort_keys=True, separators=(",", ":")).encode(
        "utf-8"
    )
    return hashlib.sha256(encoded).hexdigest()


@dataclass(frozen=True, slots=True)
class ImmutableVehicleStateSnapshot:
    """Immutable point-in-time snapshot of a simulated vehicle's state."""

    vehicle_id: str
    battery_percentage: float
    estimated_range_km: float
    odometer_km: float
    latitude: float | None
    longitude: float | None
    speed_kph: float
    operating_state: OperatingState
    is_locked: bool
    charging_status: ChargingStatus
    charging_power_kw: float
    cabin_preconditioning_active: bool
    state_version: int
    updated_at: datetime
    state_hash: str

    def to_dict(self) -> dict[str, Any]:
        """Serialize snapshot to a JSON-compatible dictionary."""
        return {
            "vehicle_id": self.vehicle_id,
            "battery_percentage": round(float(self.battery_percentage), 4),
            "estimated_range_km": round(float(self.estimated_range_km), 4),
            "odometer_km": round(float(self.odometer_km), 4),
            "latitude": self.latitude,
            "longitude": self.longitude,
            "speed_kph": round(float(self.speed_kph), 4),
            "operating_state": self.operating_state.value,
            "is_locked": bool(self.is_locked),
            "charging_status": self.charging_status.value,
            "charging_power_kw": round(float(self.charging_power_kw), 4),
            "cabin_preconditioning_active": bool(self.cabin_preconditioning_active),
            "state_version": int(self.state_version),
            "updated_at": self.updated_at.isoformat(),
            "state_hash": self.state_hash,
        }


class StateCoordinator:
    """Coordinates all vehicle state mutations and produces immutable snapshots."""

    def __init__(self, state: VehicleState) -> None:
        self.state = state
        self._lock = RLock()

    @property
    def lock(self) -> RLock:
        """Shared reentrant lock for all state mutation paths."""
        return self._lock

    def mutate(self, mutator: Callable[[VehicleState], T]) -> T:
        """Execute a state mutation under lock and increment state_version."""
        with self._lock:
            result = mutator(self.state)
            self.state.state_version += 1
            self.state.updated_at = max(datetime.now(UTC), self.state.updated_at)
            self.state.__post_init__()
            return result

    def bump_version(self) -> int:
        """Increment state_version and update timestamp under lock."""
        with self._lock:
            self.state.state_version += 1
            self.state.updated_at = max(datetime.now(UTC), self.state.updated_at)
            self.state.__post_init__()
            return self.state.state_version

    def snapshot(self) -> ImmutableVehicleStateSnapshot:
        """Return an immutable, consistent snapshot of the current state."""
        with self._lock:
            self.state.__post_init__()
            return ImmutableVehicleStateSnapshot(
                vehicle_id=self.state.vehicle_id,
                battery_percentage=self.state.battery_percentage,
                estimated_range_km=self.state.estimated_range_km,
                odometer_km=self.state.odometer_km,
                latitude=self.state.latitude,
                longitude=self.state.longitude,
                speed_kph=self.state.speed_kph,
                operating_state=self.state.operating_state,
                is_locked=self.state.is_locked,
                charging_status=self.state.charging_status,
                charging_power_kw=self.state.charging_power_kw,
                cabin_preconditioning_active=self.state.cabin_preconditioning_active,
                state_version=self.state.state_version,
                updated_at=self.state.updated_at,
                state_hash=compute_state_hash(self.state),
            )

    def normalize_transient_state(self) -> bool:
        """Normalize transient driving/charging/interrupted states on startup."""
        with self._lock:
            needs_norm = (
                self.state.operating_state != OperatingState.PARKED
                or self.state.charging_status != ChargingStatus.DISCONNECTED
                or self.state.speed_kph != 0.0
                or self.state.charging_power_kw != 0.0
            )
            if not needs_norm:
                return False
            self.state.operating_state = OperatingState.PARKED
            self.state.charging_status = ChargingStatus.DISCONNECTED
            self.state.speed_kph = 0.0
            self.state.charging_power_kw = 0.0
            self.state.state_version += 1
            self.state.updated_at = max(datetime.now(UTC), self.state.updated_at)
            self.state.__post_init__()
            return True
