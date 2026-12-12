from datetime import UTC, datetime

import pytest
from backend.app.models.vehicle_state import create_vehicle_state_document
from backend.app.schemas.vehicle_state import (
    VehicleStateResponse,
    VehicleStateUpsertRequest,
    compute_vehicle_state_hash,
)
from pydantic import ValidationError


@pytest.fixture
def valid_state_payload():
    return {
        "vehicle_id": "XEV9S000007",
        "battery_percentage": 80.0,
        "estimated_range_km": 300.0,
        "odometer_km": 120.5,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "speed_kph": 0.0,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
        "state_version": 1,
        "updated_at": datetime.now(UTC).isoformat(),
    }


def test_valid_vehicle_state_request_and_document(valid_state_payload):
    req = VehicleStateUpsertRequest(**valid_state_payload)
    doc = create_vehicle_state_document(req)

    assert doc["vehicle_id"] == "XEV9S000007"
    assert doc["state_version"] == 1
    assert isinstance(doc["state_hash"], str) and len(doc["state_hash"]) == 64
    assert doc["persisted_at"].tzinfo is not None

    response = VehicleStateResponse(**doc)
    assert response.state_hash == doc["state_hash"]


def test_paused_vehicle_state_round_trips_with_consistent_hash(valid_state_payload):
    valid_state_payload.update(
        operating_state="charging",
        charging_status="paused",
        charging_power_kw=0.0,
        state_version=2,
    )

    request = VehicleStateUpsertRequest(**valid_state_payload)
    document = create_vehicle_state_document(request)
    response = VehicleStateResponse(**document)

    assert request.charging_status == "paused"
    assert response.charging_status == "paused"
    assert response.operating_state == "charging"
    assert response.charging_power_kw == 0.0
    assert response.state_version == 2
    assert response.state_hash == compute_vehicle_state_hash(valid_state_payload)

    active_state = {
        **valid_state_payload,
        "charging_status": "charging",
        "charging_power_kw": 7.2,
    }
    assert compute_vehicle_state_hash(active_state) != response.state_hash

    next_version = {**valid_state_payload, "state_version": 3}
    assert compute_vehicle_state_hash(next_version) != response.state_hash


def test_compute_vehicle_state_hash_is_deterministic_and_sensitive(valid_state_payload):
    h1 = compute_vehicle_state_hash(valid_state_payload)
    h2 = compute_vehicle_state_hash(dict(valid_state_payload))
    assert h1 == h2

    changed = dict(valid_state_payload)
    changed["battery_percentage"] = 79.0
    assert compute_vehicle_state_hash(changed) != h1


@pytest.mark.parametrize("bad_version", [-1, True, False])
def test_invalid_state_version_rejected(valid_state_payload, bad_version):
    valid_state_payload["state_version"] = bad_version
    with pytest.raises(ValidationError):
        VehicleStateUpsertRequest(**valid_state_payload)


def test_naive_updated_at_rejected(valid_state_payload):
    valid_state_payload["updated_at"] = "2026-12-07T10:00:00"
    with pytest.raises(ValidationError):
        VehicleStateUpsertRequest(**valid_state_payload)


def test_incomplete_coordinates_rejected(valid_state_payload):
    valid_state_payload["longitude"] = None
    with pytest.raises(ValidationError):
        VehicleStateUpsertRequest(**valid_state_payload)


def test_extra_field_rejected(valid_state_payload):
    valid_state_payload["unexpected"] = "nope"
    with pytest.raises(ValidationError):
        VehicleStateUpsertRequest(**valid_state_payload)
