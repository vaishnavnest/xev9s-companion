import hashlib
import json
from datetime import datetime
from typing import Any

from backend.app.schemas.telemetry import ChargingStatus, OperatingState
from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StrictInt,
    field_validator,
    model_validator,
)


def compute_vehicle_state_hash(state_data: dict[str, Any]) -> str:
    """Compute a deterministic SHA-256 hash over durable vehicle state fields."""
    canonical = {
        "vehicle_id": str(state_data["vehicle_id"]).strip(),
        "battery_percentage": round(float(state_data["battery_percentage"]), 4),
        "estimated_range_km": round(float(state_data["estimated_range_km"]), 4),
        "odometer_km": round(float(state_data["odometer_km"]), 4),
        "latitude": (
            round(float(state_data["latitude"]), 6)
            if state_data.get("latitude") is not None
            else None
        ),
        "longitude": (
            round(float(state_data["longitude"]), 6)
            if state_data.get("longitude") is not None
            else None
        ),
        "speed_kph": round(float(state_data["speed_kph"]), 4),
        "operating_state": str(state_data["operating_state"]),
        "is_locked": bool(state_data["is_locked"]),
        "charging_status": str(state_data["charging_status"]),
        "charging_power_kw": round(float(state_data["charging_power_kw"]), 4),
        "cabin_preconditioning_active": bool(
            state_data["cabin_preconditioning_active"]
        ),
        "state_version": int(state_data["state_version"]),
    }
    encoded = json.dumps(canonical, sort_keys=True, separators=(",", ":")).encode(
        "utf-8"
    )
    return hashlib.sha256(encoded).hexdigest()


class VehicleStateUpsertRequest(BaseModel):
    """Validated vehicle state snapshot submitted for persistence."""

    model_config = ConfigDict(extra="forbid")

    vehicle_id: str = Field(min_length=1, max_length=64)
    battery_percentage: float = Field(ge=0, le=100)
    estimated_range_km: float = Field(ge=0)
    odometer_km: float = Field(ge=0)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    speed_kph: float = Field(ge=0)
    operating_state: OperatingState
    is_locked: bool
    charging_status: ChargingStatus
    charging_power_kw: float = Field(ge=0)
    cabin_preconditioning_active: bool
    state_version: StrictInt = Field(ge=0)
    updated_at: datetime
    state_hash: str | None = Field(default=None, min_length=1, max_length=128)

    @field_validator("vehicle_id")
    @classmethod
    def strip_vehicle_id(cls, value: str) -> str:
        """Strip whitespace and reject blank vehicle IDs."""
        stripped = value.strip()
        if not stripped:
            raise ValueError("vehicle_id cannot be empty or whitespace")
        return stripped

    @field_validator("updated_at")
    @classmethod
    def validate_updated_at_timezone(cls, value: datetime) -> datetime:
        """Require timezone-aware updated_at timestamps."""
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("updated_at must include a timezone")
        return value

    @field_validator("state_hash")
    @classmethod
    def strip_state_hash(cls, value: str | None) -> str | None:
        """Strip whitespace and reject blank state_hash strings."""
        if value is None:
            return None
        stripped = value.strip()
        if not stripped:
            raise ValueError("state_hash cannot be empty or whitespace")
        return stripped

    @model_validator(mode="after")
    def validate_coordinates(self) -> "VehicleStateUpsertRequest":
        """Require both GPS coordinates or neither."""
        if (self.latitude is None) != (self.longitude is None):
            raise ValueError("Latitude and longitude must both be provided")
        return self


class VehicleStateResponse(BaseModel):
    """Persisted latest vehicle state returned by the API."""

    model_config = ConfigDict(extra="ignore")

    vehicle_id: str
    battery_percentage: float
    estimated_range_km: float
    odometer_km: float
    latitude: float | None = None
    longitude: float | None = None
    speed_kph: float
    operating_state: OperatingState
    is_locked: bool
    charging_status: ChargingStatus
    charging_power_kw: float
    cabin_preconditioning_active: bool
    state_version: int
    updated_at: datetime
    persisted_at: datetime
    state_hash: str


class SimulatorAuthRequest(BaseModel):
    """Credentials submitted by a simulator to obtain a scoped JWT."""

    model_config = ConfigDict(extra="forbid")

    vehicle_id: str = Field(min_length=1, max_length=64)
    simulator_secret: str = Field(min_length=1, max_length=256)

    @field_validator("vehicle_id")
    @classmethod
    def strip_auth_vehicle_id(cls, value: str) -> str:
        """Strip whitespace and reject blank vehicle IDs."""
        stripped = value.strip()
        if not stripped:
            raise ValueError("vehicle_id cannot be empty or whitespace")
        return stripped


class SimulatorTokenResponse(BaseModel):
    """JWT access token issued to an authenticated vehicle simulator."""

    access_token: str
    token_type: str = "bearer"
    vehicle_id: str
