import json
from datetime import UTC, datetime
from unittest.mock import MagicMock

from backend.app.communication.mqtt_subscriber import MQTTSubscriber
from backend.tests.test_mqtt_telemetry_recovery import (
    _build_stack,
    _mqtt_msg,
    _telemetry_dict,
)


def test_legacy_payload_saved_without_overwriting_vehicle_state():
    handler, telemetry_col, state_col, _, mqtt_client, on_ws = _build_stack()
    legacy = _telemetry_dict(event_id=None, state_version=None)

    handler.handle_message(_mqtt_msg(legacy))

    telemetry_col.insert_one.assert_called_once()
    state_col.insert_one.assert_not_called()
    state_col.find_one_and_update.assert_not_called()
    on_ws.assert_called_once()
    mqtt_client.publish.assert_not_called()


def test_stale_state_version_saves_history_without_overwriting_state():
    handler, telemetry_col, state_col, _, mqtt_client, _ = _build_stack()
    state_col.find_one_and_update.return_value = None
    state_col.find_one.return_value = {
        "vehicle_id": "XEV9S000007",
        "state_version": 10,
        "state_hash": "newer-hash",
        "updated_at": datetime.now(UTC),
        "persisted_at": datetime.now(UTC),
    }

    handler.handle_message(_mqtt_msg(_telemetry_dict(event_id="evt-stale", state_version=5)))

    telemetry_col.insert_one.assert_called_once()
    state_col.insert_one.assert_not_called()
    ack = json.loads(mqtt_client.publish.call_args.args[1])
    assert ack["status"] == "persisted"


def test_same_version_conflicting_state_publishes_rejected_ack():
    handler, telemetry_col, state_col, _, mqtt_client, on_ws = _build_stack()
    state_col.find_one_and_update.return_value = None
    state_col.find_one.return_value = {
        "vehicle_id": "XEV9S000007",
        "state_version": 5,
        "state_hash": "existing-different-hash",
        "updated_at": datetime.now(UTC),
        "persisted_at": datetime.now(UTC),
    }

    handler.handle_message(
        _mqtt_msg(_telemetry_dict(event_id="evt-conflict", state_version=5, battery=55.0))
    )

    telemetry_col.insert_one.assert_called_once()
    on_ws.assert_not_called()
    ack = json.loads(mqtt_client.publish.call_args.args[1])
    assert ack["event_id"] == "evt-conflict"
    assert ack["status"] == "rejected"
    assert ack["reason"] == "state_hash_conflict"


def test_subscriber_uses_persistent_session_and_stable_client_id(monkeypatch):
    monkeypatch.setenv("MQTT_CLIENT_ID", "xev9s-backend-telemetry")
    sub = MQTTSubscriber(MagicMock())
    assert sub.client._client_id.decode() == "xev9s-backend-telemetry"
    assert sub.client._clean_session is False
