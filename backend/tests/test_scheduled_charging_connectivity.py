import json
from datetime import UTC, datetime, timedelta
from types import SimpleNamespace
from unittest.mock import MagicMock

import paho.mqtt.client as mqtt
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_state_repository import VehicleStateRepository
from backend.app.schemas.vehicle_state import compute_vehicle_state_hash
from backend.app.services.connectivity_monitor import ConnectivityMonitor
from backend.app.services.connectivity_service import ConnectivityService
from backend.app.services.telemetry_service import TelemetryService
from bson import ObjectId


def _make_charging_telemetry(
    *,
    event_id: str,
    state_version: int,
    charging_power_kw: float,
    battery_percentage: float = 50.0,
) -> dict:
    payload = {
        "vehicle_id": "XEV9S000007",
        "timestamp": datetime.now(UTC).isoformat(),
        "battery_percentage": battery_percentage,
        "estimated_range_km": 187.5,
        "speed_kph": 0.0,
        "odometer_km": 100.0,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "operating_state": "charging",
        "is_locked": True,
        "charging_status": "charging",
        "charging_power_kw": charging_power_kw,
        "cabin_preconditioning_active": False,
        "event_id": event_id,
        "state_version": state_version,
    }
    payload["state_hash"] = compute_vehicle_state_hash(payload)
    return payload


def test_scheduled_charging_wait_keeps_vehicle_online_and_detects_real_loss():
    telemetry_col = MagicMock()
    telemetry_col.find_one.return_value = None
    telemetry_col.insert_one.return_value.inserted_id = ObjectId()

    stored_state: dict | None = None
    state_col = MagicMock()

    def fake_find_one_and_update(filt, update, return_document=None):
        nonlocal stored_state
        if stored_state and stored_state["state_version"] < filt["state_version"]["$lt"]:
            stored_state = {**stored_state, **update["$set"]}
            return dict(stored_state)
        return None

    def fake_find_one(filt):
        return dict(stored_state) if stored_state and stored_state["vehicle_id"] == filt["vehicle_id"] else None

    def fake_insert_one(doc):
        nonlocal stored_state
        stored_state = {**doc, "_id": ObjectId()}
        return SimpleNamespace(inserted_id=stored_state["_id"])

    state_col.find_one_and_update.side_effect = fake_find_one_and_update
    state_col.find_one.side_effect = fake_find_one
    state_col.insert_one.side_effect = fake_insert_one

    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}

    conn_state = {
        "vehicle_id": "XEV9S000007",
        "is_active": True,
        "connectivity_status": ConnectivityStatus.OFFLINE.value,
        "last_communication_at": None,
        "connectivity_changed_at": None,
    }
    conn_repo = MagicMock()

    def record_comm(vehicle_id, ts):
        prev = ConnectivityStatus(conn_state["connectivity_status"])
        conn_state["connectivity_status"] = ConnectivityStatus.ONLINE.value
        conn_state["last_communication_at"] = ts
        conn_state["connectivity_changed_at"] = ts
        return dict(conn_state), prev

    conn_repo.record_communication.side_effect = record_comm
    conn_repo.find_stale_online_vehicles.side_effect = (
        lambda stale_before, limit=100: [dict(conn_state)]
        if conn_state["connectivity_status"] == "online" and conn_state["last_communication_at"] < stale_before
        else []
    )
    conn_repo.mark_vehicle_offline.side_effect = (
        lambda vehicle_id, stale_before, changed_at: conn_state.update(
            connectivity_status="offline", connectivity_changed_at=changed_at
        )
        or dict(conn_state)
    )

    conn_service = ConnectivityService(conn_repo, timeout_seconds=30)
    monitor = ConnectivityMonitor(conn_service)
    service = TelemetryService(
        telemetry_repository=TelemetryRepository(telemetry_col),
        vehicle_repository=vehicle_repo,
        connectivity_service=conn_service,
        vehicle_state_repository=VehicleStateRepository(state_col),
    )
    mqtt_client = MagicMock()
    mqtt_client.publish.return_value = SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)
    handler = MQTTTelemetryHandler(mqtt_client, service)

    topic = "xev9s/vehicles/XEV9S000007/telemetry"
    for evt in (
        _make_charging_telemetry(event_id="evt-1", state_version=1, charging_power_kw=7.2),
        _make_charging_telemetry(event_id="evt-2", state_version=2, charging_power_kw=0.0),
        _make_charging_telemetry(event_id="evt-3", state_version=2, charging_power_kw=0.0),
    ):
        handler.handle_message(SimpleNamespace(topic=topic, payload=json.dumps(evt).encode()))

    assert conn_state["connectivity_status"] == "online"
    assert conn_repo.record_communication.call_count == 3
    acks = [json.loads(c.args[1]) for c in mqtt_client.publish.call_args_list]
    assert [a["status"] for a in acks] == ["persisted", "persisted", "persisted"]

    transitions = monitor.run_once(as_of=conn_state["last_communication_at"] + timedelta(seconds=31))
    assert len(transitions) == 1
    assert conn_state["connectivity_status"] == "offline"
