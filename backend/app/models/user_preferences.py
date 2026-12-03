from datetime import UTC, datetime

from backend.app.schemas.user_preferences import (
    UserPreferencesPayload,
    to_canonical_event_types,
    to_wire_notification_types,
)


def create_user_preferences_document(
    user_id: str,
    preferences: UserPreferencesPayload,
) -> dict:
    """Build a MongoDB document storing canonical backend preference values."""
    now = datetime.now(UTC)
    canonical_types = to_canonical_event_types(
        preferences.notifications.enabledTypes
    )
    return {
        "user_id": user_id.strip(),
        "notifications": {
            "enabled_types": canonical_types,
            "low_battery_threshold_percent": (
                preferences.notifications.lowBatteryThresholdPercent
            ),
        },
        "units": {
            "distance": preferences.units.distance.value,
            "temperature": preferences.units.temperature.value,
        },
        "created_at": now,
        "updated_at": now,
    }


def document_to_preferences_payload(
    document: dict | None,
) -> UserPreferencesPayload:
    """Convert a MongoDB preferences document (or None) to the API schema."""
    if document is None:
        return UserPreferencesPayload()

    notif = document.get("notifications") or {}
    units = document.get("units") or {}

    raw_types = notif.get("enabled_types")
    if isinstance(raw_types, list):
        wire_types = to_wire_notification_types(raw_types)
    else:
        wire_types = UserPreferencesPayload().notifications.enabledTypes

    threshold = notif.get("low_battery_threshold_percent", 20)
    return UserPreferencesPayload(
        notifications={
            "enabledTypes": wire_types,
            "lowBatteryThresholdPercent": threshold,
        },
        units={
            "distance": units.get("distance", "KM"),
            "temperature": units.get("temperature", "CELSIUS"),
        },
    )
