from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.schemas.charging_event import ChargingEventType
from backend.app.schemas.history import HistoryCategory
from backend.app.schemas.notification import NotificationEventType
from backend.app.services.history_service import HistoryService

NOW = datetime(2026, 12, 1, 12, 0, tzinfo=UTC)


@pytest.fixture
def history_setup():
    vehicle_repo = MagicMock()
    vehicle_repo.get_vehicle_by_id.return_value = {
        "vehicle_id": "XEV-1",
        "is_active": False,
    }
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    notif_repo = MagicMock()
    event_repo = MagicMock()
    service = HistoryService(
        vehicle_repository=vehicle_repo,
        telemetry_repository=MagicMock(),
        charging_session_repository=MagicMock(),
        trip_repository=MagicMock(),
        command_repository=MagicMock(),
        notification_repository=notif_repo,
        charging_event_repository=event_repo,
    )
    return service, notif_repo, event_repo


@pytest.mark.parametrize("event_type", list(NotificationEventType))
def test_all_notification_event_types_list_and_detail(history_setup, event_type):
    service, notif_repo, event_repo = history_setup
    doc = {
        "notification_id": f"notif-{event_type.value}",
        "vehicle_id": "XEV-1",
        "event_type": event_type.value,
        "message": f"Event {event_type.value}",
        "metadata": {},
        "is_read": False,
        "read_at": None,
        "created_at": NOW,
    }
    notif_repo.list_notifications.return_value = ([doc], 1)
    notif_repo.get_notification_by_id.return_value = doc

    list_res = service.list_history("user-1", "XEV-1", HistoryCategory.NOTIFICATIONS)
    assert len(list_res.records) == 1
    assert list_res.records[0].event_type == event_type

    detail_res = service.get_history_detail(
        "user-1", "XEV-1", HistoryCategory.NOTIFICATIONS, doc["notification_id"]
    )
    assert detail_res.record.event_type == event_type
    event_repo.list_vehicle_events.assert_not_called()
    event_repo.get_vehicle_event.assert_not_called()


@pytest.mark.parametrize("event_type", list(ChargingEventType))
def test_all_charging_event_types_list_and_detail(history_setup, event_type):
    service, notif_repo, event_repo = history_setup
    doc = {
        "event_id": f"ev-{event_type.value}",
        "vehicle_id": "XEV-1",
        "session_id": "sess-1",
        "event_type": event_type.value,
        "timestamp": NOW,
        "battery_percentage": 50.0,
        "charging_power_kw": 7.2,
        "target_percentage": 80.0,
        "interruption_reason": None,
        "processed_at": NOW,
    }
    event_repo.list_vehicle_events.return_value = ([doc], 1)
    event_repo.get_vehicle_event.return_value = doc

    list_res = service.list_history("user-1", "XEV-1", HistoryCategory.VEHICLE_EVENTS)
    assert len(list_res.records) == 1
    assert list_res.records[0].event_type == event_type

    detail_res = service.get_history_detail(
        "user-1", "XEV-1", HistoryCategory.VEHICLE_EVENTS, doc["event_id"]
    )
    assert detail_res.record.event_type == event_type
    notif_repo.list_notifications.assert_not_called()
    notif_repo.get_notification_by_id.assert_not_called()
