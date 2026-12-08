import json
from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import MagicMock

import paho.mqtt.client as mqtt
import pytest
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.core.exceptions import StateHashConflictError
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_state_repository import VehicleStateRepository
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.schemas.vehicle_state import compute_vehicle_state_hash
from backend.app.services.telemetry_service import TelemetryService
from bson import ObjectId
from pymongo.errors import DuplicateKeyError


def _make_payload(
    odometer_km: float = 3.0999,
    state_version: int | None = 1,
    event_id: str | None = "evt-odo-1",
    state_hash: str | None = None,
) -> TelemetryPayload:
    data = {
        "vehicle_id": "XEV9S000007",
        "timestamp": datetime.now(UTC),
        "battery_percentage": 79.1732,
        "estimated_range_km": 296.8997,
        "speed_kph": 0.0,
        "odometer_km": odometer_km,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "operating_state": "parked",
        "is_locked": False,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
    }
    if event_id is not None:
        data["event_id"] = event_id
    if state_version is not None:
        data["state_version"] = state_version
        data["state_hash"] = state_hash or compute_vehicle_state_hash(data)
    return TelemetryPayload(**data)


def _build_service(previous_odometer: float | None = None):
    telemetry_col = MagicMock()
    telemetry_col.find_one.return_value = (
        {"vehicle_id": "XEV9S000007", "odometer_km": previous_odometer}
        if previous_odometer is not None
        else None
    )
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
    trip_service = MagicMock()
    on_ingested = MagicMock()
    service = TelemetryService(
        telemetry_repository=TelemetryRepository(telemetry_col),
        vehicle_repository=vehicle_repo,
        trip_service=trip_service,
        on_telemetry_ingested=on_ingested,
        vehicle_state_repository=VehicleStateRepository(state_col),
    )
    return service, telemetry_col, state_col, trip_service, on_ingested


def test_valid_original_hash_with_odometer_adjustment():
    service, telemetry_col, state_col, trip_service, on_ingested = _build_service(50.0)
    payload = _make_payload(odometer_km=3.0999, state_version=1)
    original_hash = payload.state_hash

    result = service.ingest_telemetry_event(payload)

    assert result["duplicate"] is False
    assert result["state_status"] == "created"
    saved_history = telemetry_col.insert_one.call_args.args[0]
    assert saved_history["odometer_km"] == 50.0
    assert saved_history["raw_odometer_km"] == 3.0999
    assert saved_history["state_hash"] == original_hash

    saved_state = state_col.insert_one.call_args.args[0]
    assert saved_state["odometer_km"] == 50.0
    expected_adjusted_hash = compute_vehicle_state_hash(
        {**payload.model_dump(), "odometer_km": 50.0}
    )
    assert saved_state["state_hash"] == expected_adjusted_hash
    assert saved_state["state_hash"] != original_hash
    trip_service.process_telemetry.assert_called_once()
    on_ingested.assert_called_once()


def test_invalid_original_hash_rejected_before_db_writes():
    service, telemetry_col, state_col, trip_service, on_ingested = _build_service(50.0)
    bad_payload = _make_payload(odometer_km=3.0999, state_version=1, state_hash="bad-hash")

    with pytest.raises(ValueError, match="state_hash"):
        service.ingest_telemetry_event(bad_payload)

    telemetry_col.insert_one.assert_not_called()
    state_col.insert_one.assert_not_called()
    state_col.find_one_and_update.assert_not_called()
    trip_service.process_telemetry.assert_not_called()
    on_ingested.assert_not_called()


def test_no_odometer_adjustment_keeps_original_hash():
    service, telemetry_col, state_col, _, _ = _build_service(None)
    payload = _make_payload(odometer_km=12.5, state_version=2)

    result = service.ingest_telemetry_event(payload)

    assert result["state_status"] == "created"
    saved_history = telemetry_col.insert_one.call_args.args[0]
    assert "raw_odometer_km" not in saved_history
    assert saved_history["state_hash"] == payload.state_hash
    saved_state = state_col.insert_one.call_args.args[0]
    assert saved_state["state_hash"] == payload.state_hash


def test_duplicate_event_skips_side_effects_and_acks_duplicate():
    service, telemetry_col, state_col, trip_service, on_ingested = _build_service(50.0)
    existing_doc = {
        "_id": ObjectId(),
        "vehicle_id": "XEV9S000007",
        "event_id": "evt-dup-1",
        "timestamp": datetime.now(UTC),
        "received_at": datetime.now(UTC),
    }
    telemetry_col.insert_one.side_effect = DuplicateKeyError("dup")
    telemetry_col.find_one.side_effect = [
        {"vehicle_id": "XEV9S000007", "odometer_km": 50.0},
        existing_doc,
    ]
    mqtt_client = MagicMock()
    mqtt_client.publish.return_value = SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)
    handler = MQTTTelemetryHandler(mqtt_client, service)
    payload = _make_payload(odometer_km=3.0999, state_version=1, event_id="evt-dup-1")

    handler.handle_message(
        SimpleNamespace(
            topic="xev9s/vehicles/XEV9S000007/telemetry",
            payload=payload.model_dump_json().encode("utf-8"),
        )
    )

    state_col.insert_one.assert_not_called()
    trip_service.process_telemetry.assert_not_called()
    on_ingested.assert_not_called()
    ack = json.loads(mqtt_client.publish.call_args.args[1])
    assert ack["status"] == "duplicate"


def test_legacy_telemetry_accepted_without_updating_vehicle_state():
    service, telemetry_col, state_col, _, _ = _build_service(None)
    legacy = _make_payload(odometer_km=10.0, state_version=None, event_id=None)

    result = service.ingest_telemetry_event(legacy)

    assert result["state_status"] is None
    telemetry_col.insert_one.assert_called_once()
    state_col.insert_one.assert_not_called()


def test_stale_version_and_same_version_conflict_preserved():
    service, _, state_col, _, _ = _build_service(None)
    state_col.find_one_and_update.return_value = None
    state_col.find_one.return_value = {
        "vehicle_id": "XEV9S000007",
        "state_version": 5,
        "state_hash": "existing-other-hash",
        "updated_at": datetime.now(UTC),
        "persisted_at": datetime.now(UTC),
    }

    stale_res = service.ingest_telemetry_event(_make_payload(state_version=3, event_id="evt-3"))
    assert stale_res["state_status"] == "stale"

    with pytest.raises(StateHashConflictError):
        service.ingest_telemetry_event(_make_payload(state_version=5, event_id="evt-5"))
