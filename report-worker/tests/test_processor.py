"""Unit tests for report-worker job processing, SQS polling, and local PV mode."""

import json
import signal
from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from botocore.exceptions import ClientError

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
    trips = [{
        "trip_id": "trp_1", "started_at": "2026-11-25T08:00:00Z", "ended_at": "2026-11-25T08:45:00Z",
        "distance_km": 32.5, "duration_seconds": 2700, "energy_consumed_kwh": 5.8,
    }]
    sessions = [{
        "session_id": "sess_1", "started_at": "2026-11-25T10:00:00Z", "status": "completed",
        "starting_battery_percentage": 40.0, "ending_battery_percentage": 80.0,
        "duration_seconds": 1200.0, "charging_power_kw": 7.2,
    }]
    db = _make_mock_database(vehicle, trips, sessions)
    s3_client = MagicMock()

    key = process_report_job({
        "report_id": "rep-101", "vehicle_id": "XEV-DEMO-001",
        "report_type": report_type, "format": fmt, "from": "2026-11-25", "to": "2026-11-25",
    }, db, s3_client=s3_client, bucket_name="xev9s-reports")

    assert key == f"reports/XEV-DEMO-001/rep-101.{fmt}"
    s3_client.put_object.assert_called_once()
    trip_find_args = db["trips"].find.call_args
    assert trip_find_args[0][0]["status"] == "completed"
    assert trip_find_args[0][0]["started_at"]["$gte"] == datetime(2026, 11, 25, 0, 0, tzinfo=UTC)
    assert "route" not in trip_find_args[0][1]
    assert db["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "completed"


def test_idempotency_and_regeneration_when_file_missing(tmp_path):
    db = _make_mock_database(
        {"vehicle_id": "XEV-1"}, [],
        existing_report={"report_id": "rep-1", "status": "completed", "object_key": "reports/XEV-1/rep-1.pdf"},
    )
    s3_client = MagicMock()
    assert process_report_job(
        {"report_id": "rep-1", "vehicle_id": "XEV-1", "report_type": "trip", "format": "pdf"},
        db, s3_client, "xev9s-reports",
    ) == "reports/XEV-1/rep-1.pdf"
    s3_client.put_object.assert_not_called()

    s3_client.head_object.side_effect = ClientError({"Error": {"Code": "404"}}, "HeadObject")
    assert process_report_job(
        {"report_id": "rep-1", "vehicle_id": "XEV-1", "report_type": "trip", "format": "pdf"},
        db, s3_client, "xev9s-reports",
    ) == "reports/XEV-1/rep-1.pdf"
    s3_client.put_object.assert_called_once()

    db_local = _make_mock_database(
        {"vehicle_id": "XEV-1"}, [],
        existing_report={"report_id": "rep-2", "status": "completed", "object_key": "reports/XEV-1/rep-2.csv"},
    )
    process_report_job(
        {"report_id": "rep-2", "vehicle_id": "XEV-1", "report_type": "trip", "format": "csv"},
        db_local, local_dir=tmp_path,
    )
    assert (tmp_path / "reports" / "XEV-1" / "rep-2.csv").is_file()


def test_invalid_date_range_and_path_traversal_mark_failed(tmp_path):
    db = _make_mock_database({"vehicle_id": "XEV-1"}, [])
    with pytest.raises(ValueError, match="after"):
        process_report_job({
            "report_id": "rep-bad-date", "vehicle_id": "XEV-1",
            "from": "2026-12-10", "to": "2026-12-01",
        }, db, local_dir=tmp_path)
    assert db["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "failed"

    db_bad_type = _make_mock_database({"vehicle_id": "XEV-1"}, [])
    with pytest.raises(ValueError, match="Unsupported report type"):
        process_report_job({
            "report_id": "rep-bad-type", "vehicle_id": "XEV-1", "report_type": "invalid",
        }, db_bad_type, local_dir=tmp_path)
    last_op = db_bad_type["reports"].update_one.call_args_list[-1].args[1]
    assert last_op["$set"]["status"] == "failed"
    assert "report_type" not in last_op["$set"]
    assert last_op["$setOnInsert"]["report_type"] == "invalid"

    with pytest.raises(ValueError, match="Invalid vehicle_id"):
        process_report_job({
            "report_id": "rep-trav", "vehicle_id": "../../etc", "format": "csv",
        }, db, local_dir=tmp_path)
    assert db["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "failed"

    with pytest.raises(ValueError, match="Invalid report_id"):
        process_report_job({"report_id": "../escape", "vehicle_id": "XEV-1"}, db, local_dir=tmp_path)


def test_poll_once_handles_errors_without_crashing():
    db = _make_mock_database({"vehicle_id": "XEV-DEMO-001"}, [])
    s3_client = MagicMock()
    sqs_client = MagicMock()
    sqs_client.receive_message.return_value = {
        "Messages": [
            {"MessageId": "m-ok", "ReceiptHandle": "rh-ok", "Body": json.dumps({"report_id": "rep-1", "vehicle_id": "XEV-DEMO-001", "format": "csv"})},
            {"MessageId": "m-bad", "ReceiptHandle": "rh-bad", "Body": "{invalid-json"},
            {"MessageId": "m-type", "ReceiptHandle": "rh-type", "Body": json.dumps(["not-a-dict"])},
        ]
    }
    assert worker_main.poll_once(sqs_client, s3_client, db) == 1
    sqs_client.delete_message.assert_called_once_with(QueueUrl=worker_main.REPORT_QUEUE_URL, ReceiptHandle="rh-ok")


def test_poll_local_once_claims_and_retries_transient_errors(tmp_path):
    db = _make_mock_database({"vehicle_id": "XEV-DEMO-002", "model": "XEV 9S"}, [])
    db["reports"].find_one_and_update.side_effect = [
        {"report_id": "rep-local-1", "vehicle_id": "XEV-DEMO-002", "report_type": "trip", "format": "csv"},
        None,
    ]
    assert worker_main.poll_local_once(db, local_dir=str(tmp_path)) == 1
    assert (tmp_path / "reports" / "XEV-DEMO-002" / "rep-local-1.csv").is_file()
    claim_filter = db["reports"].find_one_and_update.call_args_list[0].args[0]
    assert any(clause.get("status") == "processing" for clause in claim_filter["$or"])

    db2 = _make_mock_database({"vehicle_id": "XEV-2"}, [])
    db2["reports"].find_one_and_update.side_effect = [
        {"report_id": "rep-retry", "vehicle_id": "XEV-2", "format": "csv", "attempt_count": 0},
        None,
    ]
    blocker = tmp_path / "blocked"
    blocker.write_text("file-not-dir", encoding="utf-8")
    assert worker_main.poll_local_once(db2, local_dir=str(blocker)) == 0
    retry_set = db2["reports"].update_one.call_args_list[-1].args[1]["$set"]
    assert retry_set["status"] == "requested" and retry_set["attempt_count"] == 1

    db3 = _make_mock_database({"vehicle_id": "XEV-3"}, [])
    db3["reports"].find_one_and_update.side_effect = [
        {"report_id": "rep-exhaust", "vehicle_id": "XEV-3", "format": "csv", "attempt_count": 3},
        None,
    ]
    assert worker_main.poll_local_once(db3, local_dir=str(blocker)) == 0
    assert db3["reports"].update_one.call_args_list[-1].args[1]["$set"]["status"] == "failed"
    db3["reports"].update_many.assert_called_once()


def test_handle_shutdown_stops_loop():
    worker_main.running = True
    worker_main.handle_shutdown(signal.SIGTERM, None)
    assert worker_main.running is False
    assert worker_main._stop_event.is_set()
    worker_main.running = True
    worker_main._stop_event.clear()
