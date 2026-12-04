import json
from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

from backend.app.communication.mqtt_charging_handler import MQTTChargingHandler
from backend.app.schemas.charging_session import ChargingSessionStatus
from backend.app.schemas.notification import NotificationEventType
from backend.app.services.charging_event_service import ChargingEventService
from backend.app.services.notification_runtime import wrap_charging_callback
from backend.app.services.notification_service import NotificationService


def _make_in_memory_charging_stack():
    sessions: dict[str, dict] = {}
    notifications: list[dict] = []
    ws_charging_updates: list[dict] = []
    ws_notifications: list[dict] = []

    event_repo = MagicMock()
    session_repo = MagicMock()

    def get_active(vehicle_id, session=None):
        for doc in sessions.values():
            if doc["vehicle_id"] == vehicle_id and doc["status"] in (
                ChargingSessionStatus.ACTIVE.value,
                ChargingSessionStatus.PAUSED.value,
            ):
                return dict(doc)
        return None

    def create_session(event, target_percentage, session=None):
        doc = {
            "session_id": event.session_id,
            "vehicle_id": event.vehicle_id,
            "started_at": event.timestamp,
            "starting_battery_percentage": event.battery_percentage,
            "ending_battery_percentage": event.battery_percentage,
            "target_percentage": target_percentage,
            "charging_power_kw": event.charging_power_kw or 0.0,
            "status": ChargingSessionStatus.ACTIVE.value,
        }
        sessions[event.session_id] = doc
        return doc

    def update_session(session_id, updates, session=None):
        if session_id in sessions:
            sessions[session_id].update(updates)
            return dict(sessions[session_id])
        return None

    session_repo.get_active_session.side_effect = get_active
    session_repo.create_session.side_effect = create_session
    session_repo.update_session.side_effect = update_session

    mongo_session = MagicMock()
    mongo_client = MagicMock()
    mongo_client.start_session.return_value.__enter__.return_value = mongo_session
    mongo_session.start_transaction.return_value.__enter__.return_value = None

    charging_service = ChargingEventService(event_repo, session_repo, mongo_client)

    notif_repo = MagicMock()
    seen_dedup: set[str] = set()

    def create_notification(**kwargs):
        key = f"{kwargs['user_id']}:{kwargs['dedup_key']}"
        if key in seen_dedup:
            return None, False
        seen_dedup.add(key)
        doc = {
            "notification_id": f"notif-{len(notifications) + 1}",
            "user_id": kwargs["user_id"],
            "vehicle_id": kwargs["vehicle_id"],
            "event_type": kwargs["event_type"].value,
            "message": kwargs["message"],
            "is_read": False,
            "created_at": kwargs["created_at"] or datetime.now(UTC),
        }
        notifications.append(doc)
        return doc, True

    notif_repo.create_notification.side_effect = create_notification
    vehicle_repo = MagicMock()
    vehicle_repo.get_associated_user_ids.return_value = ["user-1"]

    notif_service = NotificationService(
        notif_repo,
        vehicle_repo,
        on_notification_created=ws_notifications.append,
    )
    callback = wrap_charging_callback(ws_charging_updates.append, notif_service)
    handler = MQTTChargingHandler(charging_service, on_charging=callback)
    return handler, sessions, ws_notifications


def test_stale_session_auto_closed_and_notifications_fired():
    handler, sessions, ws_notifications = _make_in_memory_charging_stack()
    t0 = datetime.now(UTC)
    sessions["stale-1"] = {
        "session_id": "stale-1",
        "vehicle_id": "XEV-001",
        "started_at": t0 - timedelta(minutes=10),
        "starting_battery_percentage": 20.0,
        "ending_battery_percentage": 35.0,
        "status": ChargingSessionStatus.ACTIVE.value,
    }

    topic = "xev9s/vehicles/XEV-001/charging/events"

    # New simulator starts a fresh charging session
    handler.handle_message(
        topic,
        json.dumps(
            {
                "event_id": "evt-1",
                "vehicle_id": "XEV-001",
                "session_id": "fresh-2",
                "event_type": "charging_started",
                "timestamp": t0.isoformat(),
                "battery_percentage": 50.0,
                "target_percentage": 80.0,
                "charging_power_kw": 7.2,
            }
        ).encode(),
    )
    assert sessions["stale-1"]["status"] == ChargingSessionStatus.INTERRUPTED.value
    assert sessions["fresh-2"]["status"] == ChargingSessionStatus.ACTIVE.value
    assert ws_notifications[-1]["event_type"] == NotificationEventType.CHARGING_STARTED.value

    # Complete the new session
    handler.handle_message(
        topic,
        json.dumps(
            {
                "event_id": "evt-2",
                "vehicle_id": "XEV-001",
                "session_id": "fresh-2",
                "event_type": "completed",
                "timestamp": (t0 + timedelta(minutes=5)).isoformat(),
                "battery_percentage": 80.0,
                "target_percentage": 80.0,
                "charging_power_kw": 0.0,
            }
        ).encode(),
    )
    assert sessions["fresh-2"]["status"] == ChargingSessionStatus.COMPLETED.value
    assert ws_notifications[-1]["event_type"] == NotificationEventType.CHARGING_COMPLETED.value


def test_interrupted_event_fires_charging_interrupted_notification():
    handler, sessions, ws_notifications = _make_in_memory_charging_stack()
    t0 = datetime.now(UTC)
    topic = "xev9s/vehicles/XEV-001/charging/events"

    handler.handle_message(
        topic,
        json.dumps(
            {
                "event_id": "evt-1",
                "vehicle_id": "XEV-001",
                "session_id": "sess-int",
                "event_type": "charging_started",
                "timestamp": t0.isoformat(),
                "battery_percentage": 50.0,
                "target_percentage": 80.0,
                "charging_power_kw": 7.2,
            }
        ).encode(),
    )
    handler.handle_message(
        topic,
        json.dumps(
            {
                "event_id": "evt-2",
                "vehicle_id": "XEV-001",
                "session_id": "sess-int",
                "event_type": "interrupted",
                "timestamp": (t0 + timedelta(seconds=10)).isoformat(),
                "battery_percentage": 50.0,
                "target_percentage": 80.0,
                "charging_power_kw": 0.0,
                "interruption_reason": "Charging interrupted",
            }
        ).encode(),
    )

    assert sessions["sess-int"]["status"] == ChargingSessionStatus.INTERRUPTED.value
    assert [n["event_type"] for n in ws_notifications] == [
        NotificationEventType.CHARGING_STARTED.value,
        NotificationEventType.CHARGING_INTERRUPTED.value,
    ]
