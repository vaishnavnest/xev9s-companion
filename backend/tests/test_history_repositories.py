from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from backend.app.repositories.charging_event_repository import (
    ChargingEventRepository,
)
from backend.app.repositories.command_repository import CommandRepository
from backend.app.repositories.history_query_helpers import parse_sort_spec
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.schemas.notification import NotificationEventType
from bson import ObjectId
from pymongo import ASCENDING, DESCENDING


def _mock_paginated_collection(docs, total):
    collection = MagicMock()
    cursor = MagicMock()
    cursor.sort.return_value = cursor
    cursor.skip.return_value = cursor
    cursor.limit.return_value = docs
    collection.find.return_value = cursor
    collection.count_documents.return_value = total
    return collection, cursor


@pytest.mark.parametrize("bad_sort", ["", "+", "-", "--timestamp", "bad_field"])
def test_parse_sort_spec_rejects_invalid(bad_sort):
    with pytest.raises(ValueError):
        parse_sort_spec(bad_sort, frozenset({"timestamp"}))


def test_telemetry_repository_list_and_object_id_detail():
    oid = ObjectId()
    now = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    collection, cursor = _mock_paginated_collection(
        [{"_id": oid, "vehicle_id": "XEV-1", "timestamp": now, "received_at": now}], 1
    )
    repo = TelemetryRepository(collection)

    items, total = repo.list_telemetry_history(
        "XEV-1", page=2, page_size=10, sort="+timestamp",
        from_time=now - timedelta(hours=1), to_time=now,
    )
    assert total == 1
    assert items[0]["record_id"] == str(oid)
    cursor.sort.assert_called_once_with([("timestamp", ASCENDING)])
    cursor.skip.assert_called_once_with(10)
    cursor.limit.assert_called_once_with(10)

    collection.find_one.return_value = {"_id": oid, "vehicle_id": "XEV-1", "timestamp": now}
    detail = repo.get_telemetry_by_id("XEV-1", str(oid))
    assert detail is not None
    assert detail["record_id"] == str(oid)
    collection.find_one.assert_called_once_with({"_id": oid, "vehicle_id": "XEV-1"})

    with pytest.raises(ValueError, match="Invalid telemetry record identifier"):
        repo.get_telemetry_by_id("XEV-1", "not-an-object-id")


def test_command_repository_list_with_date_range_and_pagination():
    now = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    collection, cursor = _mock_paginated_collection(
        [{"command_id": "c-1", "requested_at": now, "completed_at": None}], 1
    )
    repo = CommandRepository(collection)

    items, total = repo.list_vehicle_commands(
        "XEV-1", "user-1", page=1, page_size=5, sort="-requested_at",
        from_time=now - timedelta(days=1), to_time=now,
    )
    assert total == 1
    assert items[0]["command_id"] == "c-1"
    query = collection.find.call_args[0][0]
    assert query["vehicle_id"] == "XEV-1"
    assert query["user_id"] == "user-1"
    assert query["requested_at"] == {"$gte": now - timedelta(days=1), "$lte": now}
    cursor.sort.assert_called_once_with([("requested_at", DESCENDING)])


def test_notification_repository_date_range_and_detail():
    now = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    collection, cursor = _mock_paginated_collection(
        [{"notification_id": "n-1", "created_at": now, "read_at": None}], 1
    )
    repo = NotificationRepository(collection)

    items, total = repo.list_notifications(
        "user-1", page=1, page_size=20, vehicle_id="XEV-1",
        from_time=now - timedelta(hours=2), to_time=now,
        sort="+created_at", event_type=NotificationEventType.TRIP_COMPLETED,
    )
    assert total == 1
    assert items[0]["notification_id"] == "n-1"
    cursor.sort.assert_called_once_with([("created_at", ASCENDING)])

    collection.find_one.return_value = {"notification_id": "n-1", "created_at": now}
    detail = repo.get_notification_by_id("user-1", "n-1", vehicle_id="XEV-1")
    assert detail is not None
    collection.find_one.assert_called_once_with(
        {"notification_id": "n-1", "user_id": "user-1", "vehicle_id": "XEV-1"},
        {"_id": 0},
    )


def test_charging_event_repository_list_and_detail():
    now = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    collection, cursor = _mock_paginated_collection(
        [{"event_id": "ev-1", "vehicle_id": "XEV-1", "timestamp": now, "processed_at": now}],
        1,
    )
    repo = ChargingEventRepository(collection)

    items, total = repo.list_vehicle_events(
        "XEV-1", page=1, page_size=10, sort="-timestamp",
        from_time=now - timedelta(hours=1), to_time=now,
    )
    assert total == 1
    assert items[0]["event_id"] == "ev-1"
    cursor.sort.assert_called_once_with([("timestamp", DESCENDING)])

    collection.find_one.return_value = {"event_id": "ev-1", "timestamp": now}
    detail = repo.get_vehicle_event("XEV-1", "ev-1")
    assert detail is not None
    collection.find_one.assert_called_once_with(
        {"event_id": "ev-1", "vehicle_id": "XEV-1"}, {"_id": 0}
    )
