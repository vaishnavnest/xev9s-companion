from enum import Enum

from backend.app.schemas.notification import NotificationEventType
from pydantic import BaseModel, ConfigDict, Field, field_validator


class DistanceUnit(str, Enum):
    """Supported distance display units."""

    KM = "KM"
    MILES = "MILES"


class TemperatureUnit(str, Enum):
    """Supported temperature display units."""

    CELSIUS = "CELSIUS"
    FAHRENHEIT = "FAHRENHEIT"


class NotificationTypeWire(str, Enum):
    """Frontend wire values for notification alert preferences."""

    LOW_BATTERY = "LOW_BATTERY"
    CHARGING_STARTED = "CHARGING_STARTED"
    CHARGING_COMPLETED = "CHARGING_COMPLETED"
    CHARGING_INTERRUPTED = "CHARGING_INTERRUPTED"
    VEHICLE_UNLOCKED = "VEHICLE_UNLOCKED"
    COMMAND_FAILED = "COMMAND_FAILED"
    COMMAND_TIMED_OUT = "COMMAND_TIMED_OUT"
    VEHICLE_OFFLINE = "VEHICLE_OFFLINE"
    CONNECTIVITY_RESTORED = "CONNECTIVITY_RESTORED"
    TRIP_COMPLETED = "TRIP_COMPLETED"


_WIRE_TO_CANONICAL: dict[NotificationTypeWire, NotificationEventType] = {
    NotificationTypeWire.LOW_BATTERY: NotificationEventType.BATTERY_LOW,
    NotificationTypeWire.CHARGING_STARTED: NotificationEventType.CHARGING_STARTED,
    NotificationTypeWire.CHARGING_COMPLETED: NotificationEventType.CHARGING_COMPLETED,
    NotificationTypeWire.CHARGING_INTERRUPTED: (
        NotificationEventType.CHARGING_INTERRUPTED
    ),
    NotificationTypeWire.VEHICLE_UNLOCKED: NotificationEventType.VEHICLE_UNLOCKED,
    NotificationTypeWire.COMMAND_FAILED: NotificationEventType.COMMAND_FAILED,
    NotificationTypeWire.COMMAND_TIMED_OUT: NotificationEventType.COMMAND_TIMED_OUT,
    NotificationTypeWire.VEHICLE_OFFLINE: NotificationEventType.CONNECTIVITY_LOST,
    NotificationTypeWire.CONNECTIVITY_RESTORED: (
        NotificationEventType.CONNECTIVITY_RESTORED
    ),
    NotificationTypeWire.TRIP_COMPLETED: NotificationEventType.TRIP_COMPLETED,
}

_CANONICAL_TO_WIRE: dict[NotificationEventType, NotificationTypeWire] = {
    canonical: wire for wire, canonical in _WIRE_TO_CANONICAL.items()
}

_ALIAS_TO_CANONICAL: dict[str, NotificationEventType] = {
    **{wire.value: canonical for wire, canonical in _WIRE_TO_CANONICAL.items()},
    **{event.value.upper(): event for event in NotificationEventType},
}

DEFAULT_ENABLED_TYPES: list[str] = sorted(
    wire.value for wire in NotificationTypeWire
)


def to_canonical_event_types(values: list[str]) -> list[str]:
    """Convert wire notification types to deduplicated canonical event values."""
    result: list[str] = []
    seen: set[str] = set()
    for raw in values:
        key = raw.strip().upper()
        canonical = _ALIAS_TO_CANONICAL.get(key)
        if canonical is None:
            raise ValueError(f"Unsupported notification type: {raw}")
        if canonical.value not in seen:
            seen.add(canonical.value)
            result.append(canonical.value)
    return result


def to_wire_notification_types(values: list[str]) -> list[str]:
    """Convert stored canonical event values to sorted frontend wire values."""
    wires: set[str] = set()
    for raw in values:
        key = raw.strip().upper()
        canonical = _ALIAS_TO_CANONICAL.get(key)
        if canonical is not None and canonical in _CANONICAL_TO_WIRE:
            wires.add(_CANONICAL_TO_WIRE[canonical].value)
    return sorted(wires)


class NotificationPreferencesPayload(BaseModel):
    """Notification alert preferences matching the Flutter contract."""

    model_config = ConfigDict(extra="forbid")

    enabledTypes: list[str] = Field(
        default_factory=lambda: list(DEFAULT_ENABLED_TYPES)
    )
    lowBatteryThresholdPercent: int = Field(default=20, ge=5, le=50)

    @field_validator("enabledTypes")
    @classmethod
    def validate_enabled_types(cls, values: list[str]) -> list[str]:
        """Validate and normalize notification types to sorted wire values."""
        canonical = to_canonical_event_types(values)
        return to_wire_notification_types(canonical)


class UnitPreferencesPayload(BaseModel):
    """Display unit preferences matching the Flutter contract."""

    model_config = ConfigDict(extra="forbid")

    distance: DistanceUnit = DistanceUnit.KM
    temperature: TemperatureUnit = TemperatureUnit.CELSIUS

    @field_validator("distance", mode="before")
    @classmethod
    def normalize_distance(cls, value: object) -> object:
        return value.strip().upper() if isinstance(value, str) else value

    @field_validator("temperature", mode="before")
    @classmethod
    def normalize_temperature(cls, value: object) -> object:
        return value.strip().upper() if isinstance(value, str) else value


class UserPreferencesPayload(BaseModel):
    """Top-level user preferences request/response schema."""

    model_config = ConfigDict(extra="forbid")

    notifications: NotificationPreferencesPayload = Field(
        default_factory=NotificationPreferencesPayload
    )
    units: UnitPreferencesPayload = Field(
        default_factory=UnitPreferencesPayload
    )
