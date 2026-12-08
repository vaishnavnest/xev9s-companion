import sqlite3
from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest

from simulator.telemetry.outbox import (
    DuplicateOutboxEventError,
    OutboxStorageError,
    TelemetryOutbox,
    get_outbox_db_path,
)


def test_insert_and_retrieve_ordered_events(tmp_path):
    db_path = get_outbox_db_path("XEV9S000007", state_dir=tmp_path)
    outbox = TelemetryOutbox(db_path)
    try:
        t1 = datetime.now(UTC)
        t2 = t1 + timedelta(seconds=5)
        outbox.enqueue("evt-2", "XEV9S000007", {"seq": 2}, created_at=t2)
        outbox.enqueue("evt-1", "XEV9S000007", {"seq": 1}, created_at=t1)

        pending = outbox.get_pending("XEV9S000007")
        assert [item.event_id for item in pending] == ["evt-1", "evt-2"]
        assert pending[0].attempts == 0
        assert outbox.count_pending("XEV9S000007") == 2
    finally:
        outbox.close()


def test_duplicate_event_id_raises(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    try:
        outbox.enqueue("evt-dup", "XEV9S000007", {"battery": 80})
        with pytest.raises(DuplicateOutboxEventError):
            outbox.enqueue("evt-dup", "XEV9S000007", {"battery": 79})
        assert outbox.count_pending("XEV9S000007") == 1
    finally:
        outbox.close()


def test_restart_recovery_preserves_pending_events_and_attempts(tmp_path):
    db_path = tmp_path / "outbox.db"
    first = TelemetryOutbox(db_path)
    first.enqueue("evt-1", "XEV9S000007", {"battery": 80})
    first.record_attempt("evt-1")
    first.close()

    reopened = TelemetryOutbox(db_path)
    try:
        pending = reopened.get_pending("XEV9S000007")
        assert len(pending) == 1
        assert pending[0].event_id == "evt-1"
        assert pending[0].attempts == 1
        assert pending[0].last_attempt_at is not None
    finally:
        reopened.close()


def test_acknowledgement_deletion_requires_matching_vehicle_and_event(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    try:
        outbox.enqueue("evt-1", "XEV9S000007", {"battery": 80})
        outbox.enqueue("evt-2", "XEV9S000007", {"battery": 79})

        assert outbox.delete_acknowledged("evt-1", "OTHER-VEH") is False
        assert outbox.count_pending("XEV9S000007") == 2

        assert outbox.delete_acknowledged("evt-1", "XEV9S000007") is True
        remaining = outbox.get_pending("XEV9S000007")
        assert [item.event_id for item in remaining] == ["evt-2"]
    finally:
        outbox.close()


def test_database_error_and_closed_connection_raise_storage_error(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    outbox.close()

    with pytest.raises(OutboxStorageError):
        outbox.enqueue("evt-1", "XEV9S000007", {"battery": 80})

    with pytest.raises(OutboxStorageError):
        outbox.get_pending("XEV9S000007")


def test_interrupted_transaction_and_disk_full_raise_storage_error(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    outbox.enqueue("evt-ok", "XEV9S000007", {"battery": 80})

    mock_conn = MagicMock(spec=sqlite3.Connection)
    mock_conn.in_transaction = True
    mock_conn.execute.side_effect = [
        None,
        sqlite3.OperationalError("database or disk is full"),
        None,
    ]
    real_conn = outbox._conn
    outbox._conn = mock_conn
    try:
        with pytest.raises(OutboxStorageError, match="disk is full"):
            outbox.enqueue("evt-fail", "XEV9S000007", {"battery": 79})
        mock_conn.execute.assert_any_call("ROLLBACK")
    finally:
        outbox._conn = real_conn
        assert outbox.count_pending("XEV9S000007") == 1
        outbox.close()


def test_multiple_pending_events_limit_and_selective_deletion(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    try:
        base = datetime.now(UTC)
        for i in range(5):
            outbox.enqueue(
                f"evt-{i}",
                "XEV9S000007",
                {"seq": i},
                created_at=base + timedelta(seconds=i),
            )

        batch = outbox.get_pending("XEV9S000007", limit=3)
        assert [item.event_id for item in batch] == ["evt-0", "evt-1", "evt-2"]
        outbox.delete_acknowledged("evt-1", "XEV9S000007")
        assert [item.event_id for item in outbox.get_pending("XEV9S000007")] == [
            "evt-0",
            "evt-2",
            "evt-3",
            "evt-4",
        ]
    finally:
        outbox.close()
