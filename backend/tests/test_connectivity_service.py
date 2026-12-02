from datetime import UTC, datetime, timedelta, timezone
from unittest.mock import MagicMock

import pytest
from pymongo.errors import PyMongoError

from backend.app.core.exceptions import VehicleNotActiveError
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.services.connectivity_service import (
    ConnectivityService,
    ConnectivityTransition,
)


@pytest.fixture
def mock_repo():
    return MagicMock()


@pytest.fixture
def service(mock_repo):
    return ConnectivityService(mock_repo, timeout_seconds=30)


def test_initial_communication_sets_online_without_restoration(
    service, mock_repo
):
    now = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_repo.record_communication.return_value = (
        {
            "vehicle_id": "XEV9S-001",
            "connectivity_status": "online",
            "last_communication_at": now,
            "connectivity_changed_at": now,
        },
        None,
    )

    result = service.process_communication(" XEV9S-001 ", now)

    assert result.vehicle_id == "XEV9S-001"
    assert result.status == ConnectivityStatus.ONLINE
    assert result.transition == ConnectivityTransition.INITIAL_ONLINE
    assert result.transitioned is False
    mock_repo.record_communication.assert_called_once_with("XEV9S-001", now)


def test_normal_communication_updates_timestamp_without_transition(
    service, mock_repo
):
    now = datetime(2026, 11, 30, 10, 1, tzinfo=UTC)
    changed = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)
    mock_repo.record_communication.return_value = (
        {
            "vehicle_id": "XEV9S-001",
            "connectivity_status": "online",
            "last_communication_at": now,
            "connectivity_changed_at": changed,
        },
        ConnectivityStatus.ONLINE,
    )

    result = service.process_communication("XEV9S-001", now)

    assert result.status == ConnectivityStatus.ONLINE
    assert result.transition == ConnectivityTransition.NONE
    assert result.transitioned is False
    assert result.last_communication_at == now


def test_offline_to_online_reports_genuine_restoration(service, mock_repo):
    now = datetime(2026, 11, 30, 10, 5, tzinfo=UTC)
    mock_repo.record_communication.return_value = (
        {
            "vehicle_id": "XEV9S-001",
            "connectivity_status": "online",
            "last_communication_at": now,
            "connectivity_changed_at": now,
        },
        ConnectivityStatus.OFFLINE,
    )

    result = service.process_communication("XEV9S-001", now)

    assert result.status == ConnectivityStatus.ONLINE
    assert result.transition == ConnectivityTransition.RESTORED_ONLINE
    assert result.transitioned is True


def test_stale_vehicle_transitions_to_offline(service, mock_repo):
    now = datetime(2026, 11, 30, 10, 1, tzinfo=UTC)
    expected_cutoff = now - timedelta(seconds=30)
    mock_repo.mark_vehicle_offline.return_value = {
        "vehicle_id": "XEV9S-001",
        "connectivity_status": "offline",
        "last_communication_at": expected_cutoff - timedelta(seconds=10),
        "connectivity_changed_at": now,
    }

    result = service.mark_vehicle_offline("XEV9S-001", as_of=now)

    assert result is not None
    assert result.status == ConnectivityStatus.OFFLINE
    assert result.transition == ConnectivityTransition.BECAME_OFFLINE
    assert result.transitioned is True
    mock_repo.mark_vehicle_offline.assert_called_once_with(
        vehicle_id="XEV9S-001",
        stale_before=expected_cutoff,
        changed_at=now,
    )


def test_repeated_or_outdated_offline_attempt_reports_no_transition(
    service, mock_repo
):
    now = datetime(2026, 11, 30, 10, 1, tzinfo=UTC)
    mock_repo.mark_vehicle_offline.return_value = None

    result = service.mark_vehicle_offline("XEV9S-001", as_of=now)

    assert result is None


def test_unknown_or_inactive_vehicle_raises_vehicle_not_active(
    service, mock_repo
):
    mock_repo.record_communication.return_value = (None, None)

    with pytest.raises(VehicleNotActiveError):
        service.process_communication("XEV9S-999")


@pytest.mark.parametrize("bad_id", ["", "   ", 123, None])
def test_invalid_vehicle_identifiers_are_rejected(service, bad_id):
    with pytest.raises((ValueError, TypeError), match="Vehicle identifier"):
        service.process_communication(bad_id)

    with pytest.raises((ValueError, TypeError), match="Vehicle identifier"):
        service.mark_vehicle_offline(bad_id)


def test_naive_and_offset_timestamps_are_normalized_to_utc(
    service, mock_repo
):
    naive_ts = datetime(2026, 11, 30, 10, 0, 0)
    offset_tz = timezone(timedelta(hours=5, minutes=30))
    ist_ts = datetime(2026, 11, 30, 15, 30, 0, tzinfo=offset_tz)
    expected_utc = datetime(2026, 11, 30, 10, 0, 0, tzinfo=UTC)

    mock_repo.record_communication.return_value = (
        {
            "vehicle_id": "XEV9S-001",
            "connectivity_status": "online",
            "last_communication_at": expected_utc,
            "connectivity_changed_at": expected_utc,
        },
        None,
    )

    service.process_communication("XEV9S-001", naive_ts)
    service.process_communication("XEV9S-001", ist_ts)

    for call in mock_repo.record_communication.call_args_list:
        assert call.args[1] == expected_utc
        assert call.args[1].tzinfo == UTC


@pytest.mark.parametrize("bad_ts", ["2026-11-30T10:00:00Z", 1700000000, object()])
def test_invalid_timestamps_are_rejected(service, bad_ts):
    with pytest.raises(TypeError, match="Timestamp must be a datetime"):
        service.process_communication("XEV9S-001", bad_ts)


def test_database_failure_is_propagated(service, mock_repo):
    mock_repo.record_communication.side_effect = PyMongoError("write failed")
    mock_repo.mark_vehicle_offline.side_effect = PyMongoError("write failed")

    with pytest.raises(PyMongoError):
        service.process_communication("XEV9S-001")

    with pytest.raises(PyMongoError):
        service.mark_vehicle_offline("XEV9S-001")
