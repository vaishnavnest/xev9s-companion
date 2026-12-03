from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.user import UserProfileUpdate
from backend.app.schemas.user_preferences import (
    DEFAULT_ENABLED_TYPES,
    DistanceUnit,
    TemperatureUnit,
    UserPreferencesPayload,
)
from backend.app.services.notification_service import NotificationService
from backend.app.services.user_service import UserService


@pytest.fixture
def service():
    return UserService(users=MagicMock(), preferences=MagicMock())


def test_get_profile(service):
    now = datetime.now(UTC)
    profile = service.get_profile(
        {
            "id": "u1",
            "full_name": "Alex Driver",
            "email": "alex@example.com",
            "created_at": now,
        }
    )
    assert profile.userId == "u1"
    assert profile.name == "Alex Driver"
    assert profile.email == "alex@example.com"
    assert profile.createdAt == now


def test_update_profile_success_and_missing(service):
    now = datetime.now(UTC)
    service.users.update_user_name.return_value = {
        "_id": "u1",
        "full_name": "Alex Updated",
        "email": "alex@example.com",
        "created_at": now,
    }
    res = service.update_profile("u1", UserProfileUpdate(name="Alex Updated"))
    assert res.name == "Alex Updated"

    service.users.update_user_name.return_value = None
    with pytest.raises(ValueError, match="User account not found"):
        service.update_profile("u1", UserProfileUpdate(name="Alex Updated"))


def test_get_preferences_returns_defaults_when_none(service):
    service.preferences.get_preferences.return_value = None
    prefs = service.get_preferences("u1")
    assert prefs.notifications.enabledTypes == DEFAULT_ENABLED_TYPES
    assert prefs.notifications.lowBatteryThresholdPercent == 20
    assert prefs.units.distance == DistanceUnit.KM
    assert prefs.units.temperature == TemperatureUnit.CELSIUS


def test_update_preferences_round_trip(service):
    payload = UserPreferencesPayload(
        notifications={
            "enabledTypes": ["LOW_BATTERY"],
            "lowBatteryThresholdPercent": 30,
        },
        units={"distance": "MILES", "temperature": "FAHRENHEIT"},
    )
    service.preferences.upsert_preferences.return_value = {
        "user_id": "u1",
        "notifications": {
            "enabled_types": ["battery_low"],
            "low_battery_threshold_percent": 30,
        },
        "units": {"distance": "MILES", "temperature": "FAHRENHEIT"},
    }
    result = service.update_preferences("u1", payload)
    assert result == payload


def test_notification_service_filters_disabled_user_events():
    notif_repo = MagicMock()
    vehicle_repo = MagicMock()
    prefs_repo = MagicMock()
    vehicle_repo.get_associated_user_ids.return_value = ["u1", "u2"]
    prefs_repo.is_event_enabled.side_effect = (
        lambda uid, evt: uid == "u1"
    )
    notif_repo.create_notification.return_value = (
        {"notification_id": "n1"},
        True,
    )

    notif_service = NotificationService(
        notif_repo, vehicle_repo, user_preferences_repository=prefs_repo
    )
    created = notif_service.notify_vehicle_event(
        vehicle_id="v1",
        event_type=NotificationEventType.BATTERY_LOW,
        message="Low battery",
        dedup_key="k1",
    )
    assert len(created) == 1
    notif_repo.create_notification.assert_called_once()
    assert notif_repo.create_notification.call_args.kwargs["user_id"] == "u1"
