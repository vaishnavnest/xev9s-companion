from datetime import UTC, datetime
from unittest.mock import MagicMock

from backend.app.core.indexes import ensure_database_indexes
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.notification import NotificationEventType
from bson import ObjectId
from pymongo import DESCENDING
from pymongo.errors import DuplicateKeyError


def test_create_notification_success():
    collection = MagicMock()
    repo = NotificationRepository(collection)
    ts = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)

    doc, created = repo.create_notification(
        user_id="user-1",
        vehicle_id="XEV-001",
        event_type=NotificationEventType.TRIP_COMPLETED,
        message="Trip completed.",
        dedup_key="trip_completed:trp_1",
        created_at=ts,
    )

    assert created is True
    assert doc is not None
    assert doc["user_id"] == "user-1"
    assert doc["vehicle_id"] == "XEV-001"
    assert doc["event_type"] == "trip_completed"
    assert doc["is_read"] is False
    assert doc["read_at"] is None
    assert doc["created_at"] == ts
    collection.insert_one.assert_called_once()


def test_create_notification_duplicate_key_is_idempotent():
    collection = MagicMock()
    collection.insert_one.side_effect = DuplicateKeyError("dup")
    repo = NotificationRepository(collection)

    doc, created = repo.create_notification(
        user_id="user-1",
        vehicle_id="XEV-001",
        event_type=NotificationEventType.TRIP_COMPLETED,
        message="Trip completed.",
        dedup_key="trip_completed:trp_1",
    )

    assert created is False
    assert doc is None


def test_list_notifications_scopes_to_user_and_filters():
    collection = MagicMock()
    cursor = MagicMock()
    cursor.sort.return_value = cursor
    cursor.skip.return_value = cursor
    cursor.limit.return_value = [{"notification_id": "n-1"}]
    collection.find.return_value = cursor
    collection.count_documents.return_value = 1
    repo = NotificationRepository(collection)

    items, total = repo.list_notifications(
        user_id="user-1",
        page=2,
        page_size=10,
        vehicle_id="XEV-001",
        is_read=False,
    )

    assert total == 1
    assert items == [{"notification_id": "n-1"}]
    expected_query = {"user_id": "user-1", "vehicle_id": "XEV-001", "is_read": False}
    collection.count_documents.assert_called_once_with(expected_query)
    collection.find.assert_called_once_with(expected_query, {"_id": 0})
    cursor.sort.assert_called_once_with([("created_at", DESCENDING)])
    cursor.skip.assert_called_once_with(10)
    cursor.limit.assert_called_once_with(10)


def test_mark_as_read_enforces_user_ownership():
    collection = MagicMock()
    collection.find_one_and_update.return_value = None
    repo = NotificationRepository(collection)

    result = repo.mark_as_read(user_id="user-2", notification_id="n-1")

    assert result is None
    filter_arg = collection.find_one_and_update.call_args[0][0]
    assert filter_arg == {"notification_id": "n-1", "user_id": "user-2"}


def test_vehicle_repository_get_associated_user_ids():
    vehicles = MagicMock()
    associations = MagicMock()
    uid1, uid2 = ObjectId(), ObjectId()
    associations.find.return_value = [{"user_id": uid1}, {"user_id": uid2}]
    repo = VehicleRepository(vehicles, associations)

    user_ids = repo.get_associated_user_ids("XEV-001")

    assert user_ids == [str(uid1), str(uid2)]
    associations.find.assert_called_once_with(
        {"vehicle_id": "XEV-001", "association_status": "active"},
        {"_id": 0, "user_id": 1},
    )


def test_ensure_database_indexes_creates_notification_indexes():
    database = MagicMock()
    ensure_database_indexes(database)

    names = [
        call.kwargs["name"]
        for call in database["notifications"].create_index.call_args_list
    ]
    assert "uq_notifications_notification_id" in names
    assert "uq_notifications_user_dedup_key" in names
    assert "idx_notifications_user_created" in names
    assert "idx_notifications_user_vehicle_created" in names
