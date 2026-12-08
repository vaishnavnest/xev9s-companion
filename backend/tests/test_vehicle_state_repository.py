from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import (
    StaleStateVersionError,
    StateHashConflictError,
)
from backend.app.core.indexes import ensure_database_indexes
from backend.app.repositories.vehicle_state_repository import (
    VehicleStateRepository,
)
from bson import ObjectId
from pymongo import ASCENDING
from pymongo.errors import DuplicateKeyError


def _sample_doc(version: int = 1, state_hash: str = "hash-1") -> dict:
    now = datetime.now(UTC)
    return {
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
        "updated_at": now,
        "persisted_at": now,
        "state_hash": state_hash,
    }


def test_upsert_state_creates_when_missing():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    collection.find_one.return_value = None
    collection.insert_one.return_value.inserted_id = ObjectId()
    repo = VehicleStateRepository(collection)

    doc, status = repo.upsert_state(_sample_doc(version=1, state_hash="h1"))

    assert status == "created"
    assert doc["state_version"] == 1
    collection.insert_one.assert_called_once()


def test_upsert_state_updates_when_newer():
    collection = MagicMock()
    updated = _sample_doc(version=2, state_hash="h2")
    collection.find_one_and_update.return_value = updated
    repo = VehicleStateRepository(collection)

    doc, status = repo.upsert_state(_sample_doc(version=2, state_hash="h2"))

    assert status == "updated"
    assert doc["state_version"] == 2
    collection.insert_one.assert_not_called()


def test_upsert_state_unchanged_on_same_version_and_hash():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    collection.find_one.return_value = _sample_doc(version=3, state_hash="h3")
    repo = VehicleStateRepository(collection)

    doc, status = repo.upsert_state(_sample_doc(version=3, state_hash="h3"))

    assert status == "unchanged"
    assert doc["state_hash"] == "h3"


def test_upsert_state_raises_on_same_version_hash_conflict():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    collection.find_one.return_value = _sample_doc(version=3, state_hash="h3")
    repo = VehicleStateRepository(collection)

    with pytest.raises(StateHashConflictError):
        repo.upsert_state(_sample_doc(version=3, state_hash="different-hash"))


def test_upsert_state_raises_on_stale_version():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    collection.find_one.return_value = _sample_doc(version=5, state_hash="h5")
    repo = VehicleStateRepository(collection)

    with pytest.raises(StaleStateVersionError):
        repo.upsert_state(_sample_doc(version=4, state_hash="h4"))


def test_upsert_state_handles_concurrent_insert_duplicate_key():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    collection.find_one.side_effect = [
        None,
        _sample_doc(version=2, state_hash="h2"),
    ]
    collection.insert_one.side_effect = DuplicateKeyError("dup")
    repo = VehicleStateRepository(collection)

    with pytest.raises(StaleStateVersionError):
        repo.upsert_state(_sample_doc(version=1, state_hash="h1"))


def test_ensure_database_indexes_creates_vehicle_state_and_telemetry_indexes():
    database = MagicMock()
    collections = {}

    def get_collection(name: str) -> MagicMock:
        if name not in collections:
            collections[name] = MagicMock()
        return collections[name]

    database.__getitem__.side_effect = get_collection
    ensure_database_indexes(database)

    collections["vehicle_states"].create_index.assert_called_once_with(
        [("vehicle_id", ASCENDING)],
        unique=True,
        name="uq_vehicle_states_vehicle_id",
    )
    collections["vehicle_telemetry"].create_index.assert_any_call(
        [("vehicle_id", ASCENDING), ("event_id", ASCENDING)],
        unique=True,
        partialFilterExpression={"event_id": {"$type": "string"}},
        name="uq_vehicle_telemetry_vehicle_event_id",
    )
