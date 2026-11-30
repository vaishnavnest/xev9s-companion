from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import NotificationNotFoundError
from backend.app.schemas.notification import NotificationEventType
from backend.app.services.notification_service import NotificationService


def _make_doc(user_id: str, notif_id: str = "n-1") -> dict:
    return {
        "notification_id": notif_id,
        "user_id": user_id,
        "vehicle_id": "XEV-001",
        "event_type": "trip_completed",
        "message": "Trip completed.",
        "metadata": {},
        "is_read": False,
        "read_at": None,
        "created_at": datetime.now(UTC),
    }


def test_notify_vehicle_event_fans_out_to_associated_users():
    repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_associated_user_ids.return_value = ["u1", "u2", "u1"]
    repo.create_notification.side_effect = [
        (_make_doc("u1", "n-1"), True),
        (_make_doc("u2", "n-2"), True),
    ]
    ws_callback = MagicMock()
    service = NotificationService(repo, vehicle_repo, ws_callback)

    created = service.notify_vehicle_event(
        vehicle_id="XEV-001",
        event_type=NotificationEventType.TRIP_COMPLETED,
        message="Trip completed.",
        dedup_key="trip_completed:t1",
    )

    assert len(created) == 2
    assert repo.create_notification.call_count == 2
    assert ws_callback.call_count == 2


def test_duplicate_notification_suppresses_websocket_broadcast():
    repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_associated_user_ids.return_value = ["u1"]
    repo.create_notification.return_value = (None, False)
    ws_callback = MagicMock()
    service = NotificationService(repo, vehicle_repo, ws_callback)

    created = service.notify_vehicle_event(
        vehicle_id="XEV-001",
        event_type=NotificationEventType.CHARGING_STARTED,
        message="Charging started.",
        dedup_key="charging_started:s1",
    )

    assert created == []
    ws_callback.assert_not_called()


def test_websocket_failure_does_not_undo_persistence():
    repo = MagicMock()
    vehicle_repo = MagicMock()
    repo.create_notification.return_value = (_make_doc("u1"), True)
    ws_callback = MagicMock(side_effect=RuntimeError("ws failed"))
    service = NotificationService(repo, vehicle_repo, ws_callback)

    created = service.notify_user_event(
        user_id="u1",
        vehicle_id="XEV-001",
        event_type=NotificationEventType.COMMAND_FAILED,
        message="Remote lock command failed.",
        dedup_key="command_failed:c1",
    )

    assert len(created) == 1
    repo.create_notification.assert_called_once()


def test_connectivity_entry_points():
    repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_associated_user_ids.return_value = ["u1"]
    repo.create_notification.side_effect = [
        (_make_doc("u1", "n-lost"), True),
        (_make_doc("u1", "n-restored"), True),
    ]
    service = NotificationService(repo, vehicle_repo)
    ts = datetime(2026, 11, 30, 12, 0, tzinfo=UTC)

    lost = service.notify_connectivity_lost("XEV-001", ts)
    restored = service.notify_connectivity_restored("XEV-001", ts)

    assert len(lost) == 1
    assert len(restored) == 1
    assert (
        repo.create_notification.call_args_list[0].kwargs["event_type"]
        == NotificationEventType.CONNECTIVITY_LOST
    )
    assert (
        repo.create_notification.call_args_list[1].kwargs["event_type"]
        == NotificationEventType.CONNECTIVITY_RESTORED
    )


def test_mark_notification_read_raises_when_missing():
    repo = MagicMock()
    repo.mark_as_read.return_value = None
    service = NotificationService(repo, MagicMock())

    with pytest.raises(NotificationNotFoundError):
        service.mark_notification_read("u1", "missing-id")
