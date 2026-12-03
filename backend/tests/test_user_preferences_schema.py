import pytest
from backend.app.schemas.user import UserProfileUpdate
from backend.app.schemas.user_preferences import (
    DEFAULT_ENABLED_TYPES,
    DistanceUnit,
    TemperatureUnit,
    UserPreferencesPayload,
    to_canonical_event_types,
    to_wire_notification_types,
)
from pydantic import ValidationError


def test_user_profile_update_valid_and_trimmed():
    payload = UserProfileUpdate(name="  Alex Driver  ")
    assert payload.name == "Alex Driver"


def test_user_profile_update_rejects_blank_and_extra():
    with pytest.raises(ValidationError):
        UserProfileUpdate(name="   ")

    with pytest.raises(ValidationError):
        UserProfileUpdate(name="Alex", email="hack@example.com")


def test_user_profile_update_rejects_over_100_chars():
    with pytest.raises(ValidationError):
        UserProfileUpdate(name="a" * 101)


def test_user_preferences_defaults():
    prefs = UserPreferencesPayload()
    assert prefs.notifications.enabledTypes == DEFAULT_ENABLED_TYPES
    assert len(prefs.notifications.enabledTypes) == 10
    assert prefs.notifications.lowBatteryThresholdPercent == 20
    assert prefs.units.distance == DistanceUnit.KM
    assert prefs.units.temperature == TemperatureUnit.CELSIUS


def test_user_preferences_normalizes_and_validates():
    prefs = UserPreferencesPayload(
        notifications={
            "enabledTypes": ["VEHICLE_OFFLINE", "LOW_BATTERY", "battery_low"],
            "lowBatteryThresholdPercent": 15,
        },
        units={"distance": "miles", "temperature": "fahrenheit"},
    )
    assert prefs.notifications.enabledTypes == ["LOW_BATTERY", "VEHICLE_OFFLINE"]
    assert prefs.notifications.lowBatteryThresholdPercent == 15
    assert prefs.units.distance == DistanceUnit.MILES
    assert prefs.units.temperature == TemperatureUnit.FAHRENHEIT


def test_user_preferences_rejects_invalid_inputs():
    with pytest.raises(ValidationError):
        UserPreferencesPayload(
            notifications={"enabledTypes": ["UNKNOWN_TYPE"]}
        )

    with pytest.raises(ValidationError):
        UserPreferencesPayload(notifications={"lowBatteryThresholdPercent": 4})

    with pytest.raises(ValidationError):
        UserPreferencesPayload(notifications={"lowBatteryThresholdPercent": 51})

    with pytest.raises(ValidationError):
        UserPreferencesPayload(units={"distance": "LIGHTYEARS"})


def test_canonical_and_wire_mappings():
    canonical = to_canonical_event_types(["LOW_BATTERY", "VEHICLE_OFFLINE"])
    assert canonical == ["battery_low", "connectivity_lost"]
    assert to_wire_notification_types(canonical) == [
        "LOW_BATTERY",
        "VEHICLE_OFFLINE",
    ]
