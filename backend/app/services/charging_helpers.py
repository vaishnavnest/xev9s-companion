from typing import Any


def build_default_charging_preferences(vehicle_id: str) -> dict[str, Any]:
    """Return default charging preferences when a vehicle has none saved."""
    return {
        "vehicle_id": vehicle_id,
        "target_percentage": 80.0,
        "schedule_enabled": False,
        "scheduled_start_time": None,
        "scheduled_end_time": None,
        "scheduled_days": [],
        "timezone": "UTC",
        "stop_charging_at_target": True,
    }


def enrich_charging_overview(
    preferences: dict[str, Any],
    active_session: dict[str, Any] | None,
    latest_telemetry: dict[str, Any] | None,
) -> dict[str, Any]:
    """Merge saved/default preferences with active session and live telemetry."""
    return {
        **preferences,
        "active_session": active_session,
        "battery_percentage": (
            latest_telemetry.get("battery_percentage")
            if latest_telemetry is not None
            else None
        ),
        "charging_power_kw": (
            latest_telemetry.get("charging_power_kw")
            if latest_telemetry is not None
            else None
        ),
    }
