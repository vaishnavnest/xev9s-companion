from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.security import create_access_token, create_simulator_token
from backend.app.routes.auth import router as auth_router
from backend.app.routes.vehicle_states import router as vehicle_states_router
from backend.app.schemas.vehicle_state import compute_vehicle_state_hash
from bson import ObjectId
from fastapi import FastAPI
from fastapi.testclient import TestClient


@pytest.fixture
def state_app():
    app = FastAPI()
    app.include_router(auth_router)
    app.include_router(vehicle_states_router)
    db = MagicMock()
    collections = {
        "vehicles": MagicMock(),
        "user_vehicles": MagicMock(),
        "users": MagicMock(),
        "sessions": MagicMock(),
        "vehicle_states": MagicMock(),
    }
    db.__getitem__.side_effect = collections.__getitem__
    app.state.database = db
    app.state._collections = collections
    return app


def _sample_state(version: int = 1) -> dict:
    now = datetime.now(UTC)
    payload = {
        "vehicle_id": "XEV9S000007",
        "battery_percentage": 80.0,
        "estimated_range_km": 300.0,
        "odometer_km": 10.0,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "speed_kph": 0.0,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
        "state_version": version,
        "updated_at": now.isoformat(),
    }
    payload["state_hash"] = compute_vehicle_state_hash(payload)
    return payload


def test_simulator_token_endpoint_success_and_failures(state_app, monkeypatch):
    monkeypatch.setenv("SIMULATOR_AUTH_SECRET", "super-secret-sim-key-12345")
    state_app.state._collections["vehicles"].find_one.return_value = {
        "vehicle_id": "XEV9S000007",
        "is_active": True,
    }
    client = TestClient(state_app)

    res = client.post(
        "/auth/simulator/token",
        json={"vehicle_id": "XEV9S000007", "simulator_secret": "super-secret-sim-key-12345"},
    )
    assert res.status_code == 200
    assert res.json()["vehicle_id"] == "XEV9S000007"
    assert res.json()["access_token"]

    bad = client.post(
        "/auth/simulator/token",
        json={"vehicle_id": "XEV9S000007", "simulator_secret": "wrong-secret"},
    )
    assert bad.status_code == 401


def test_get_vehicle_state_not_found_and_found(state_app):
    cols = state_app.state._collections
    cols["vehicles"].find_one.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    cols["vehicle_states"].find_one.return_value = None
    token = create_simulator_token("XEV9S000007")
    client = TestClient(state_app)

    not_found = client.get(
        "/vehicles/XEV9S000007/state",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert not_found.status_code == 404
    assert not_found.json()["error"]["code"] == "VEHICLE_STATE_NOT_FOUND"

    stored = _sample_state(version=3)
    stored["persisted_at"] = datetime.now(UTC)
    stored["updated_at"] = datetime.now(UTC)
    cols["vehicle_states"].find_one.return_value = stored

    ok = client.get(
        "/vehicles/XEV9S000007/state",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert ok.status_code == 200
    assert ok.json()["state_version"] == 3


def test_get_vehicle_state_for_user_ownership_and_unauth(state_app):
    cols = state_app.state._collections
    user_oid = ObjectId()
    cols["users"].find_one.return_value = {
        "_id": user_oid,
        "email": "u@example.com",
        "full_name": "User",
        "is_active": True,
        "created_at": datetime.now(UTC),
    }
    cols["vehicles"].find_one.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    cols["user_vehicles"].find_one.return_value = None
    client = TestClient(state_app)

    unauth = client.get("/vehicles/XEV9S000007/state")
    assert unauth.status_code == 401

    user_token = create_access_token(str(user_oid))
    denied = client.get(
        "/vehicles/XEV9S000007/state",
        headers={"Authorization": f"Bearer {user_token}"},
    )
    assert denied.status_code == 403


def test_put_vehicle_state_requires_simulator_and_handles_conflicts(state_app):
    cols = state_app.state._collections
    cols["vehicles"].find_one.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    cols["vehicle_states"].find_one_and_update.return_value = None
    cols["vehicle_states"].find_one.return_value = {
        **_sample_state(version=5),
        "updated_at": datetime.now(UTC),
        "persisted_at": datetime.now(UTC),
    }
    sim_token = create_simulator_token("XEV9S000007")
    user_token = create_access_token(str(ObjectId()))
    client = TestClient(state_app)

    user_put = client.put(
        "/vehicles/XEV9S000007/state",
        json=_sample_state(version=6),
        headers={"Authorization": f"Bearer {user_token}"},
    )
    assert user_put.status_code == 401

    stale_put = client.put(
        "/vehicles/XEV9S000007/state",
        json=_sample_state(version=4),
        headers={"Authorization": f"Bearer {sim_token}"},
    )
    assert stale_put.status_code == 409
    assert stale_put.json()["error"]["code"] == "STALE_STATE_VERSION"

    conflict_payload = _sample_state(version=5)
    conflict_payload["battery_percentage"] = 42.0
    conflict_payload["state_hash"] = compute_vehicle_state_hash(conflict_payload)
    conflict_put = client.put(
        "/vehicles/XEV9S000007/state",
        json=conflict_payload,
        headers={"Authorization": f"Bearer {sim_token}"},
    )
    assert conflict_put.status_code == 409
    assert conflict_put.json()["error"]["code"] == "STATE_HASH_CONFLICT"
