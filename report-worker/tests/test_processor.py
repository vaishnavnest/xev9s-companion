"""Unit tests for report-worker job processing, SQS polling, and local PV mode."""

import json
import signal
from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest

import main as worker_main
from processor import process_report_job


def _make_mock_database(vehicle: dict | None, trips: list[dict], sessions=None, existing_report=None):
    collections = {
        "vehicles": MagicMock(),
        "reports": MagicMock(),
        "trips": MagicMock(),
        "charging_sessions": MagicMock(),
    }
    collections["vehicles"].find_one.return_value = vehicle
    collections["reports"].find_one.return_value = existing_report
    collections["trips"].find.return_value.sort.return_value = trips
    collections["charging_sessions"].find.return_value.sort.return_value = sessions or []
    db = MagicMock()
    db.__getitem__.side_effect = collections.__getitem__
    return db


@pytest.mark.parametrize("report_type", ["trip", "energy"])
@pytest.mark.parametrize("fmt", ["pdf", "csv"])
def test_process_report_job_all_combinations(report_type, fmt):
    vehicle = {"vehicle_id": "XEV-DEMO-001", "model": "XEV 9S"}
    trips = [
        {
            "trip_id": "trp_1",
            "started_at": "2026-11-25T08:00:00Z",
            "ended_at": "2026-11-25T08:45:00Z",
            "distance_km": 32.5,
            "duration_seconds": 2700,
            "energy_consumed_kwh": 5.8,
        }
    ]
    sessions = [
        {
            "session_id": "sess_1",
            "started_at": "2026-11-25T10:00:00Z",
            "status": "completed",
            "starting_battery_percentage": 40.0,
            "ending_battery_percentage": 80.0,
            "duration_seconds": 1200.0,
            "charging_power_kw": 7.2,
        }
    ]
    db = _make_mock_database(vehicle, trips, sessions)
    s3_client = MagicMock()

    key = process_report_job(
        {
            "report_id": "rep-101",
            "user_id": "user-1",
            "vehicle_id": "XEV-DEMO-001",
            "report_type": report_type,
            "format": fmt,
            "from": "2026-11-25",
            "to": "2026-11-25",
        },
        db,
        s3_client=s3_client,
        bucket_name="xev9s-reports",
    )

    assert key == f"reports/XEV-DEMO-001/rep-101.{fmt}"
    s3_client.put_object.assert_called_once()
    trip_query = db["trips"].find.call_args[0][0]
    assert trip_query["status"] == "completed"
    assert trip_query["started_at"]["$gte"] == datetime(2026, 11, 25, 0, 0, tzinfo=UTC)
    assert trip_query["started_at"]["$lt"] == datetime(2026, 11, 26, 0, 0, tzinfo=UTC)

    last_set = db["reports"].update_one.call_args_list[-1].args[1]["$set"]
    assert last_set["status"] == "completed"
    assert last_set["object_key"] == key
    assert last_set["file_size_bytes"] > 0


def test_process_report_job_idempotent_on_duplicate_delivery():
    db = _make_mock_database(
        {"vehicle_id": "XEV-1"}, [],
        existing_report={"report_id": "rep-1", "status": "completed", "object_key": "reports/XEV-1/rep-1.pdf"},
    )
    s3_client = MagicMock()
    key = process_report_job(
        {"report_id": "rep-1", "vehicle_id": "XEV-1", "report_type": "trip", "format": "pdf"},
        db, s3_client, "xev9s-reports",
    )
    assert key == "reports/XEV-1/rep-1.pdf"
    s3_client.put_object.assert_not_called()


def test_process_report_job_s3_or_vehicle_failure_marks_failed():
    db = _make_mock_database(None, [])
    s3_client = MagicMock()

    with pytest.raises(ValueError, match="Vehicle not found"):
        process_report_job(
            {"report_id": "rep-404", "vehicle_id": "UNKNOWN", "format": "csv"},
            db, s3_client, "xev9s-reports",
        )
    assert db["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "failed"

    db2 = _make_mock_database({"vehicle_id": "XEV-1"}, [])
    s3_client.put_object.side_effect = RuntimeError("S3 down")
    with pytest.raises(RuntimeError, match="S3 down"):
        process_report_job(
            {"report_id": "rep-500", "vehicle_id": "XEV-1", "format": "pdf"},
            db2, s3_client, "xev9s-reports",
        )
    assert db2["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "failed"


def test_poll_once_deletes_on_success_and_keeps_on_failure():
    db = _make_mock_database({"vehicle_id": "XEV-DEMO-001"}, [])
    s3_client = MagicMock()
    sqs_client = MagicMock()
    sqs_client.receive_message.return_value = {
        "Messages": [
            {
                "MessageId": "msg-ok",
                "ReceiptHandle": "rh-ok",
                "Body": json.dumps({"report_id": "rep-1", "vehicle_id": "XEV-DEMO-001", "format": "csv"}),
            },
            {"MessageId": "msg-bad", "ReceiptHandle": "rh-bad", "Body": "{invalid-json"},
        ]
    }
    assert worker_main.poll_once(sqs_client, s3_client, db) == 1
    sqs_client.delete_message.assert_called_once_with(
        QueueUrl=worker_main.REPORT_QUEUE_URL, ReceiptHandle="rh-ok"
    )


def test_poll_local_once_writes_to_pv_without_aws(tmp_path):
    vehicle = {"vehicle_id": "XEV-DEMO-002", "model": "XEV 9S"}
    db = _make_mock_database(vehicle, [])
    db["reports"].find_one_and_update.side_effect = [
        {
            "report_id": "rep-local-1",
            "vehicle_id": "XEV-DEMO-002",
            "report_type": "trip",
            "format": "csv",
        },
        None,
    ]

    processed = worker_main.poll_local_once(db, local_dir=str(tmp_path))

    assert processed == 1
    out_file = tmp_path / "reports" / "XEV-DEMO-002" / "rep-local-1.csv"
    assert out_file.exists()
    assert b"XEV-DEMO-002" in out_file.read_bytes()
    last_update = db["reports"].update_one.call_args_list[-1].args[1]["$set"]
    assert last_update["status"] == "completed"


def test_handle_shutdown_stops_loop():
    worker_main.running = True
    worker_main.handle_shutdown(signal.SIGTERM, None)
    assert worker_main.running is False
    worker_main.running = True
