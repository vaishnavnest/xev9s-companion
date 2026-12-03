from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.core.security import create_access_token
from backend.app.repositories.user_repository import UserRepository
from backend.app.routes import users as user_routes
from backend.app.schemas.user_preferences import DEFAULT_ENABLED_TYPES
from fastapi import FastAPI
from fastapi.testclient import TestClient


@pytest.fixture
def api(monkeypatch):
    app = FastAPI()
    app.include_router(user_routes.router)
    now = datetime.now(UTC)
    store: dict[str, dict] = {}
    users = {
        "user-1": {
            "_id": "user-1",
            "id": "user-1",
            "email": "u1@example.com",
            "full_name": "User One",
            "is_active": True,
            "created_at": now,
        },
        "user-2": {
            "_id": "user-2",
            "id": "user-2",
            "email": "u2@example.com",
            "full_name": "User Two",
            "is_active": True,
            "created_at": now,
        },
    }
    active_user_id = {"value": "user-1"}

    class FakePrefsCollection:
        def find_one(self, query, projection=None):
            return store.get(query["user_id"])

        def find_one_and_update(self, query, update, upsert=False, return_document=None):
            uid = query["user_id"]
            doc = dict(store.get(uid, {}))
            doc.update(update.get("$set", {}))
            if uid not in store:
                doc.update(update.get("$setOnInsert", {}))
            store[uid] = doc
            return doc

    class FakeUsersCollection:
        def find_one_and_update(self, query, update, return_document=None):
            return None

    app.state.database = {
        "users": FakeUsersCollection(),
        "user_preferences": FakePrefsCollection(),
    }

    monkeypatch.setattr(
        UserRepository,
        "update_user_name",
        lambda self, uid, name: (
            users[uid].__setitem__("full_name", name.strip()) or users[uid]
            if uid in users
            else None
        ),
    )
    app.dependency_overrides[get_current_user] = lambda: users[active_user_id["value"]]
    return TestClient(app), active_user_id


def test_get_and_patch_profile(api):
    client, _ = api
    res = client.get("/users/me")
    assert res.status_code == 200
    assert res.json()["userId"] == "user-1"
    assert res.json()["name"] == "User One"
    assert res.json()["email"] == "u1@example.com"

    patch = client.patch("/users/me", json={"name": "  Alex Updated  "})
    assert patch.status_code == 200
    assert patch.json()["name"] == "Alex Updated"
    assert patch.json()["email"] == "u1@example.com"


def test_patch_profile_rejects_invalid_and_email_fields(api):
    client, _ = api
    assert client.patch("/users/me", json={"name": "   "}).status_code == 422
    assert (
        client.patch(
            "/users/me", json={"name": "Valid", "email": "new@example.com"}
        ).status_code
        == 422
    )


def test_preferences_defaults_save_and_user_isolation(api):
    client, active_user_id = api
    default_res = client.get("/users/me/preferences")
    assert default_res.status_code == 200
    assert default_res.json() == {
        "notifications": {
            "enabledTypes": DEFAULT_ENABLED_TYPES,
            "lowBatteryThresholdPercent": 20,
        },
        "units": {"distance": "KM", "temperature": "CELSIUS"},
    }

    payload = {
        "notifications": {
            "enabledTypes": ["LOW_BATTERY", "VEHICLE_OFFLINE"],
            "lowBatteryThresholdPercent": 15,
        },
        "units": {"distance": "MILES", "temperature": "FAHRENHEIT"},
    }
    put_res = client.put("/users/me/preferences", json=payload)
    assert put_res.status_code == 200
    assert put_res.json() == payload
    assert client.get("/users/me/preferences").json() == payload

    active_user_id["value"] = "user-2"
    u2_res = client.get("/users/me/preferences")
    assert u2_res.status_code == 200
    assert u2_res.json()["units"]["distance"] == "KM"


def test_put_preferences_rejects_invalid_payload(api):
    client, _ = api
    bad = client.put(
        "/users/me/preferences",
        json={"notifications": {"lowBatteryThresholdPercent": 99}},
    )
    assert bad.status_code == 422


def test_users_endpoints_require_auth():
    app = FastAPI()
    app.state.database = {"users": MagicMock(), "user_preferences": MagicMock()}
    app.include_router(user_routes.router)
    client = TestClient(app)

    assert client.get("/users/me").status_code == 401
    assert client.patch("/users/me", json={"name": "Test"}).status_code == 401
    assert client.get("/users/me/preferences").status_code == 401
    assert client.put("/users/me/preferences", json={}).status_code == 401

    token = create_access_token("missing")
    assert (
        client.get(
            "/users/me", headers={"Authorization": f"Bearer {token}"}
        ).status_code
        == 401
    )
