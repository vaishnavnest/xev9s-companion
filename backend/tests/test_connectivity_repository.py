from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from pymongo import ReturnDocument
from pymongo.errors import PyMongoError

from backend.app.repositories.connectivity_repository import (
    ConnectivityRepository,
    ConnectivityStatus,
)


@pytest.fixture
def mock_vehicles():
    return MagicMock()


@pytest.fixture
def repo(mock_vehicles):
    return ConnectivityRepository(mock_vehicles)


def test_record_communication_initial_sets_online_without_previous_status(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_vehicles.find_one_and_update.side_effect = [
        None,
        {"vehicle_id": "XEV9S-001", "is_active": True},
    ]

    doc, previous_status = repo.record_communication("XEV9S-001", now)

    assert previous_status is None
    assert doc is not None
    assert doc["connectivity_status"] == ConnectivityStatus.ONLINE.value
    assert doc["last_communication_at"] == now
    assert doc["connectivity_changed_at"] == now
    assert mock_vehicles.find_one_and_update.call_count == 2


def test_record_communication_when_already_online_updates_timestamp_only(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 5, tzinfo=UTC)
    changed = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_vehicles.find_one_and_update.return_value = {
        "vehicle_id": "XEV9S-001",
        "connectivity_status": "online",
        "last_communication_at": now,
        "connectivity_changed_at": changed,
    }

    doc, previous_status = repo.record_communication("XEV9S-001", now)

    assert previous_status == ConnectivityStatus.ONLINE
    assert doc["last_communication_at"] == now
    assert doc["connectivity_changed_at"] == changed
    args, kwargs = mock_vehicles.find_one_and_update.call_args
    assert args[1] == {"$max": {"last_communication_at": now}}
    assert kwargs["return_document"] == ReturnDocument.AFTER


def test_record_communication_from_offline_reports_offline_previous_status(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 10, tzinfo=UTC)
    mock_vehicles.find_one_and_update.side_effect = [
        None,
        {
            "vehicle_id": "XEV9S-001",
            "is_active": True,
            "connectivity_status": "offline",
        },
    ]

    doc, previous_status = repo.record_communication("XEV9S-001", now)

    assert previous_status == ConnectivityStatus.OFFLINE
    assert doc["connectivity_status"] == "online"
    assert doc["connectivity_changed_at"] == now


def test_record_communication_returns_none_for_inactive_or_missing_vehicle(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_vehicles.find_one_and_update.side_effect = [None, None, None]

    doc, previous_status = repo.record_communication("UNKNOWN", now)

    assert doc is None
    assert previous_status is None


def test_mark_vehicle_offline_uses_conditional_atomic_filter(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 1, tzinfo=UTC)
    stale_before = now - timedelta(seconds=30)
    mock_vehicles.find_one_and_update.return_value = {
        "vehicle_id": "XEV9S-001",
        "connectivity_status": "offline",
        "last_communication_at": stale_before - timedelta(seconds=5),
        "connectivity_changed_at": now,
    }

    doc = repo.mark_vehicle_offline("XEV9S-001", stale_before, now)

    assert doc is not None
    assert doc["connectivity_status"] == "offline"
    args, kwargs = mock_vehicles.find_one_and_update.call_args
    assert args[0] == {
        "vehicle_id": "XEV9S-001",
        "is_active": True,
        "connectivity_status": "online",
        "last_communication_at": {"$lt": stale_before},
    }
    assert args[1] == {
        "$set": {
            "connectivity_status": "offline",
            "connectivity_changed_at": now,
        }
    }
    assert kwargs["return_document"] == ReturnDocument.AFTER


def test_mark_vehicle_offline_returns_none_when_not_matched(
    repo, mock_vehicles
):
    now = datetime(2026, 11, 30, 10, 1, tzinfo=UTC)
    mock_vehicles.find_one_and_update.return_value = None

    result = repo.mark_vehicle_offline(
        "XEV9S-001", now - timedelta(seconds=30), now
    )

    assert result is None


def test_find_stale_online_vehicles_normalizes_naive_datetimes(
    repo, mock_vehicles
):
    cutoff = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    naive_ts = datetime(2026, 11, 30, 9, 59)
    mock_vehicles.find.return_value.limit.return_value = [
        {"vehicle_id": "XEV9S-001", "last_communication_at": naive_ts}
    ]

    results = repo.find_stale_online_vehicles(cutoff, limit=50)

    assert len(results) == 1
    assert results[0]["last_communication_at"].tzinfo == UTC
    mock_vehicles.find.return_value.limit.assert_called_once_with(50)


def test_repository_propagates_pymongo_errors(repo, mock_vehicles):
    now = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_vehicles.find_one_and_update.side_effect = PyMongoError("db down")

    with pytest.raises(PyMongoError):
        repo.record_communication("XEV9S-001", now)

    with pytest.raises(PyMongoError):
        repo.mark_vehicle_offline("XEV9S-001", now, now)


@pytest.mark.parametrize(
    ("prev_minute", "incoming_minute", "expected_last_minute"),
    [
        (0, 10, 10),
        (15, 10, 15),
    ],
)
def test_offline_reconnect_uses_max_and_never_moves_timestamp_backwards(
    repo, mock_vehicles, prev_minute, incoming_minute, expected_last_minute
):
    prev_ts = datetime(2026, 11, 30, 10, prev_minute, tzinfo=UTC)
    incoming_ts = datetime(2026, 11, 30, 10, incoming_minute, tzinfo=UTC)
    expected_ts = datetime(2026, 11, 30, 10, expected_last_minute, tzinfo=UTC)
    mock_vehicles.find_one_and_update.side_effect = [
        None,
        {
            "vehicle_id": "XEV9S-001",
            "is_active": True,
            "connectivity_status": "offline",
            "last_communication_at": prev_ts,
        },
    ]

    doc, prev_status = repo.record_communication("XEV9S-001", incoming_ts)

    assert prev_status == ConnectivityStatus.OFFLINE
    assert doc["last_communication_at"] == expected_ts
    assert doc["connectivity_changed_at"] == incoming_ts
    update_doc = mock_vehicles.find_one_and_update.call_args_list[1].args[1]
    assert update_doc["$max"] == {"last_communication_at": incoming_ts}
    assert "last_communication_at" not in update_doc["$set"]
