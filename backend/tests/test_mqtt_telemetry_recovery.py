import json
from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import MagicMock

import paho.mqtt.client as mqtt
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_state_repository import VehicleStateRepository
from backend.app.schemas.vehicle_state import compute_vehicle_state_hash
from backend.app.services.telemetry_service import TelemetryService
from bson import ObjectId
from pymongo.errors import DuplicateKeyError, PyMongoError


def _telemetry_dict(
    vehicle_id: str = "XEV9S000007",
    battery: float = 80.0,
    event_id: str | None = "evt-1",
    state_version: int | None = 1,
    include_hash: bool = True,
) -> dict:
    data = {
        "vehicle_id": vehicle_id,
        "timestamp": datetime.now(UTC).isoformat(),
        "battery_percentage": battery,
        "estimated_range_km": 300.0,
        "speed_kph": 0.0,
        "odometer_km": 100.0,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
    }
    if event_id is not None:
        data["event_id"] = event_id
    if state_version is not None:
        data["state_version"] = state_version
        if include_hash:
            data["state_hash"] = compute_vehicle_state_hash(data)
    return data


def _mqtt_msg(payload: dict | bytes, topic: str = "xev9s/vehicles/XEV9S000007/telemetry"):
    raw = payload if isinstance(payload, bytes) else json.dumps(payload).encode("utf-8")
    return SimpleNamespace(topic=topic, payload=raw)


def _build_stack():
    telemetry_col = MagicMock()
    telemetry_col.find_one.return_value = None
    telemetry_col.insert_one.return_value.inserted_id = ObjectId()

    state_col = MagicMock()
    state_col.find_one_and_update.return_value = None
    state_col.find_one.return_value = None
    state_col.insert_one.return_value.inserted_id = ObjectId()

    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {
        "vehicle_id": "XEV9S000007",
        "is_active": True,
    }

    service = TelemetryService(
        telemetry_repository=TelemetryRepository(telemetry_col),
        vehicle_repository=vehicle_repo,
        vehicle_state_repository=VehicleStateRepository(state_col),
    )
    mqtt_client = MagicMock()
    mqtt_client.publish.return_value = SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)
    on_ws = MagicMock()
    handler = MQTTTelemetryHandler(mqtt_client, service, on_telemetry=on_ws)
    return handler, telemetry_col, state_col, vehicle_repo, mqtt_client, on_ws


def test_successful_telemetry_persists_state_and_publishes_ack():
    handler, telemetry_col, state_col, _, mqtt_client, on_ws = _build_stack()
    payload = _telemetry_dict(event_id="evt-10", state_version=1)

    handler.handle_message(_mqtt_msg(payload))

    telemetry_col.insert_one.assert_called_once()
    state_col.insert_one.assert_called_once()
    on_ws.assert_called_once()
    mqtt_client.publish.assert_called_once()
    topic, raw_ack = mqtt_client.publish.call_args.args
    assert topic == "xev9s/vehicles/XEV9S000007/telemetry/ack"
    assert mqtt_client.publish.call_args.kwargs["qos"] == 1
    ack = json.loads(raw_ack)
    assert ack["event_id"] == "evt-10"
    assert ack["status"] == "persisted"


def test_duplicate_delivery_and_lost_ack_redelivery():
    handler, telemetry_col, state_col, _, mqtt_client, on_ws = _build_stack()
    existing_doc = {
        "_id": ObjectId(),
        "vehicle_id": "XEV9S000007",
        "event_id": "evt-dup",
        "timestamp": datetime.now(UTC),
        "received_at": datetime.now(UTC),
    }
    telemetry_col.insert_one.side_effect = DuplicateKeyError("dup")
    telemetry_col.find_one.side_effect = [None, existing_doc]

    handler.handle_message(_mqtt_msg(_telemetry_dict(event_id="evt-dup", state_version=2)))

    state_col.insert_one.assert_not_called()
    on_ws.assert_not_called()
    ack = json.loads(mqtt_client.publish.call_args.args[1])
    assert ack["event_id"] == "evt-dup"
    assert ack["status"] == "duplicate"


def test_temporary_mongodb_failure_sends_no_ack():
    handler, telemetry_col, _, _, mqtt_client, _ = _build_stack()
    telemetry_col.insert_one.side_effect = PyMongoError("transient outage")

    handler.handle_message(_mqtt_msg(_telemetry_dict(event_id="evt-temp", state_version=1)))

    mqtt_client.publish.assert_not_called()


def test_invalid_payload_publishes_rejected_ack_when_event_id_present():
    handler, _, _, _, mqtt_client, _ = _build_stack()
    bad_payload = _telemetry_dict(event_id="evt-bad", state_version=1)
    bad_payload["battery_percentage"] = 999.0

    handler.handle_message(_mqtt_msg(bad_payload))

    ack = json.loads(mqtt_client.publish.call_args.args[1])
    assert ack["event_id"] == "evt-bad"
    assert ack["status"] == "rejected"
    assert ack["reason"] == "invalid_payload"
