from datetime import datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.indexes import ensure_database_indexes
from backend.app.repositories.user_preferences_repository import (
    UserPreferencesRepository,
)
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.user_preferences import UserPreferencesPayload
from pymongo import ASCENDING, ReturnDocument


@pytest.fixture
def collection():
    return MagicMock()


@pytest.fixture
def repo(collection):
    return UserPreferencesRepository(collection)


def test_get_preferences_projects_out_id(repo, collection):
    expected = {"user_id": "u1", "notifications": {}, "units": {}}
    collection.find_one.return_value = expected

    result = repo.get_preferences(" u1 ")

    assert result == expected
    collection.find_one.assert_called_once_with({"user_id": "u1"}, {"_id": 0})


def test_upsert_preferences(repo, collection):
    payload = UserPreferencesPayload(
        notifications={
            "enabledTypes": ["LOW_BATTERY"],
            "lowBatteryThresholdPercent": 15,
        },
        units={"distance": "MILES", "temperature": "FAHRENHEIT"},
    )
    collection.find_one_and_update.return_value = {"user_id": "u1"}

    result = repo.upsert_preferences(" u1 ", payload)

    assert result == {"user_id": "u1"}
    args, kwargs = collection.find_one_and_update.call_args
    assert args[0] == {"user_id": "u1"}
    assert kwargs["upsert"] is True
    assert kwargs["return_document"] == ReturnDocument.AFTER
    update = args[1]
    assert update["$set"]["notifications"]["enabled_types"] == ["battery_low"]
    assert update["$set"]["notifications"]["low_battery_threshold_percent"] == 15
    assert update["$set"]["units"] == {
        "distance": "MILES",
        "temperature": "FAHRENHEIT",
    }
    assert isinstance(update["$setOnInsert"]["created_at"], datetime)


def test_is_event_enabled_defaults_true_when_missing(repo, collection):
    collection.find_one.return_value = None
    assert repo.is_event_enabled("u1", NotificationEventType.BATTERY_LOW) is True


def test_is_event_enabled_respects_saved_list(repo, collection):
    collection.find_one.return_value = {
        "user_id": "u1",
        "notifications": {"enabled_types": ["charging_started"]},
    }
    assert (
        repo.is_event_enabled("u1", NotificationEventType.CHARGING_STARTED)
        is True
    )
    assert repo.is_event_enabled("u1", NotificationEventType.BATTERY_LOW) is False


def test_ensure_database_indexes_creates_user_preferences_index():
    collections = {}
    db = MagicMock()
    db.__getitem__.side_effect = lambda name: collections.setdefault(
        name, MagicMock()
    )
    ensure_database_indexes(db)
    collections["user_preferences"].create_index.assert_called_once_with(
        [("user_id", ASCENDING)],
        unique=True,
        name="uq_user_preferences_user_id",
    )
