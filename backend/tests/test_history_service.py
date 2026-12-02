from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import (
    HistoryRecordNotFoundError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.schemas.history import HistoryCategory
from backend.app.schemas.trip import TripStatus
from backend.app.services.history_service import HistoryService

NOW = datetime(2026, 12, 1, 12, 0, tzinfo=UTC)


@pytest.fixture
def setup():
    repos = {
        "vehicle": MagicMock(),
        "telemetry": MagicMock(),
        "session": MagicMock(),
        "trip": MagicMock(),
        "command": MagicMock(),
        "notification": MagicMock(),
        "event": MagicMock(),
    }
    repos["vehicle"].get_vehicle_by_id.return_value = {
        "vehicle_id": "XEV-1",
        "is_active": False,  # Inactive vehicle must still allow historical retrieval
    }
    repos["vehicle"].is_vehicle_associated_with_user.return_value = True
    service = HistoryService(
        repos["vehicle"], repos["telemetry"], repos["session"],
        repos["trip"], repos["command"], repos["notification"], repos["event"],
    )
    return service, repos


def _sample_records():
    return {
        HistoryCategory.TELEMETRY: {
            "record_id": "507f1f77bcf86cd799439011",
            "vehicle_id": "XEV-1", "timestamp": NOW, "received_at": NOW,
            "battery_percentage": 80.0, "estimated_range_km": 300.0,
            "speed_kph": 0.0, "odometer_km": 100.0, "latitude": None,
            "longitude": None, "operating_state": "parked", "is_locked": True,
            "charging_status": "disconnected", "charging_power_kw": 0.0,
            "cabin_preconditioning_active": False,
        },
        HistoryCategory.CHARGING_SESSIONS: {
            "session_id": "sess-1", "vehicle_id": "XEV-1", "started_at": NOW,
            "ended_at": NOW, "starting_battery_percentage": 20.0,
            "ending_battery_percentage": 80.0, "target_percentage": 80.0,
            "final_target_percentage": 80.0, "charging_power_kw": 7.2,
            "duration_seconds": 3600.0, "status": "completed",
        },
        HistoryCategory.TRIPS: {
            "trip_id": "trp-1", "vehicle_id": "XEV-1", "status": "completed",
            "started_at": NOW, "ended_at": NOW,
            "start_location": {"latitude": 12.9, "longitude": 77.5},
            "route": [],
        },
        HistoryCategory.COMMANDS: {
            "command_id": "cmd-1", "vehicle_id": "XEV-1", "operation": "lock",
            "status": "succeeded", "requested_at": NOW, "completed_at": NOW,
        },
        HistoryCategory.NOTIFICATIONS: {
            "notification_id": "notif-1", "vehicle_id": "XEV-1",
            "event_type": "trip_completed", "message": "Done",
            "metadata": {}, "is_read": False, "created_at": NOW,
        },
        HistoryCategory.VEHICLE_EVENTS: {
            "event_id": "ev-1", "vehicle_id": "XEV-1",
            "event_type": "charging_started", "timestamp": NOW, "processed_at": NOW,
        },
    }


@pytest.mark.parametrize("category", list(HistoryCategory))
def test_list_history_all_categories_inactive_vehicle_allowed(setup, category):
    service, repos = setup
    doc = _sample_records()[category]
    repos["telemetry"].list_telemetry_history.return_value = ([doc], 1)
    repos["session"].get_session_history.return_value = ([doc], 1)
    repos["trip"].list_trips.return_value = ([doc], 1)
    repos["command"].list_vehicle_commands.return_value = ([doc], 1)
    repos["notification"].list_notifications.return_value = ([doc], 1)
    repos["event"].list_vehicle_events.return_value = ([doc], 1)

    res = service.list_history("user-1", "XEV-1", category, page=1, page_size=20)
    assert res.category == category
    assert res.vehicle_id == "XEV-1"
    assert len(res.records) == 1
    assert res.pagination.total_items == 1
    if category == HistoryCategory.TRIPS:
        assert repos["trip"].list_trips.call_args.kwargs["status"] == TripStatus.COMPLETED.value
    repos["notification"].mark_as_read.assert_not_called()


@pytest.mark.parametrize("category", list(HistoryCategory))
def test_get_history_detail_all_categories(setup, category):
    service, repos = setup
    doc = _sample_records()[category]
    repos["telemetry"].get_telemetry_by_id.return_value = doc
    repos["session"].get_session.return_value = doc
    repos["trip"].get_trip_by_id.return_value = doc
    repos["command"].get_command.return_value = doc
    repos["notification"].get_notification_by_id.return_value = doc
    repos["event"].get_vehicle_event.return_value = doc

    res = service.get_history_detail("user-1", "XEV-1", category, "rec-1")
    assert res.category == category
    assert res.vehicle_id == "XEV-1"


def test_history_service_validation_and_access_errors(setup):
    service, repos = setup

    with pytest.raises(ValueError, match="Filter timestamps must include a timezone"):
        service.list_history(
            "user-1", "XEV-1", HistoryCategory.TELEMETRY,
            from_time=datetime(2026, 12, 1),
        )

    with pytest.raises(ValueError, match="Start filter timestamp cannot be after"):
        service.list_history(
            "user-1", "XEV-1", HistoryCategory.TELEMETRY,
            from_time=NOW, to_time=NOW - timedelta(minutes=1),
        )

    with pytest.raises(ValueError, match="Unsupported sort field"):
        service.list_history("user-1", "XEV-1", HistoryCategory.TRIPS, sort="-bogus")

    repos["vehicle"].is_vehicle_associated_with_user.return_value = False
    with pytest.raises(VehicleAccessDeniedError):
        service.list_history("user-1", "XEV-1", HistoryCategory.COMMANDS)

    repos["vehicle"].get_vehicle_by_id.return_value = None
    with pytest.raises(VehicleNotActiveError):
        service.list_history("user-1", "XEV-1", HistoryCategory.COMMANDS)


def test_history_detail_rejects_other_vehicle_and_ongoing_trip(setup):
    service, repos = setup

    repos["session"].get_session.return_value = {"session_id": "s1", "vehicle_id": "OTHER"}
    with pytest.raises(HistoryRecordNotFoundError):
        service.get_history_detail("user-1", "XEV-1", HistoryCategory.CHARGING_SESSIONS, "s1")

    repos["trip"].get_trip_by_id.return_value = {
        "trip_id": "t1", "vehicle_id": "XEV-1", "status": "ongoing"
    }
    with pytest.raises(HistoryRecordNotFoundError):
        service.get_history_detail("user-1", "XEV-1", HistoryCategory.TRIPS, "t1")
