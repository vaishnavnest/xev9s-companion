"""Report job processor: reads MongoDB data, generates files, stores to S3 or local PV."""

import itertools
import logging
import os
import re
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from botocore.exceptions import BotoCoreError, ClientError
from pymongo.database import Database

from analytics import parse_date_range
from generator import generate_report_bytes

logger = logging.getLogger("report-worker")

_SAFE_ID_RE = re.compile(r"^[A-Za-z0-9._-]+$")
MAX_REPORT_RECORDS = int(os.getenv("MAX_REPORT_RECORDS", "5000"))

_TRIP_PROJECTION = {
    "_id": 0, "trip_id": 1, "started_at": 1, "ended_at": 1, "distance_km": 1,
    "duration_seconds": 1, "average_speed_kmh": 1, "energy_consumed_kwh": 1,
    "start_location": 1, "end_location": 1,
}
_SESSION_PROJECTION = {
    "_id": 0, "session_id": 1, "started_at": 1, "status": 1,
    "starting_battery_percentage": 1, "ending_battery_percentage": 1,
    "duration_seconds": 1, "average_charging_power_kw": 1,
    "peak_charging_power_kw": 1, "charging_power_kw": 1,
}


def _validate_safe_id(raw_value: Any, field_name: str) -> str:
    """Validate an identifier used in filenames/object keys to prevent path traversal."""
    if not isinstance(raw_value, str):
        raise TypeError(f"Invalid {field_name}: must be a non-empty string")
    value = raw_value.strip()
    if not value or value in {".", ".."} or not _SAFE_ID_RE.fullmatch(value):
        raise ValueError(f"Invalid {field_name}: contains disallowed characters")
    return value


def _resolve_safe_local_path(local_dir: str | Path, object_key: str) -> Path:
    """Resolve local_dir / object_key and guarantee the path stays inside local_dir."""
    base_dir = Path(local_dir).resolve()
    target = (base_dir / object_key).resolve()
    if not target.is_relative_to(base_dir):
        raise ValueError(f"Unsafe local report path: {object_key}")
    return target


def _update_report_status(
    database: Database,
    report_id: str,
    status: str,
    extra_fields: dict[str, Any] | None = None,
    insert_defaults: dict[str, Any] | None = None,
) -> None:
    """Update report job status and metadata in MongoDB using lowercase OpenAPI statuses."""
    update_doc: dict[str, Any] = {"status": status, "updated_at": datetime.now(UTC)}
    if extra_fields:
        update_doc.update(extra_fields)
    update_ops: dict[str, Any] = {"$set": update_doc}
    if insert_defaults:
        update_ops["$setOnInsert"] = insert_defaults
    database["reports"].update_one({"report_id": report_id}, update_ops, upsert=True)


def _fetch_report_inputs(
    database: Database,
    vehicle_id: str,
    report_type: str,
    start_dt: datetime | None,
    end_dt: datetime | None,
) -> tuple[dict[str, Any], list[dict[str, Any]], list[dict[str, Any]]]:
    """Retrieve vehicle record, bounded completed trips, and charging sessions in range."""
    vehicle = database["vehicles"].find_one({"vehicle_id": vehicle_id})
    if vehicle is None:
        raise ValueError(f"Vehicle not found: {vehicle_id}")

    trip_query: dict[str, Any] = {"vehicle_id": vehicle_id, "status": "completed"}
    if start_dt is not None and end_dt is not None:
        trip_query["started_at"] = {"$gte": start_dt, "$lt": end_dt}
    trip_cursor = database["trips"].find(trip_query, _TRIP_PROJECTION).sort("started_at", 1)
    trips = list(itertools.islice(trip_cursor, MAX_REPORT_RECORDS))

    sessions: list[dict[str, Any]] = []
    if report_type == "energy":
        session_query: dict[str, Any] = {"vehicle_id": vehicle_id}
        if start_dt is not None and end_dt is not None:
            session_query["started_at"] = {"$gte": start_dt, "$lt": end_dt}
        sess_cursor = database["charging_sessions"].find(
            session_query, _SESSION_PROJECTION
        ).sort("started_at", 1)
        sessions = list(itertools.islice(sess_cursor, MAX_REPORT_RECORDS))

    return vehicle, trips, sessions


def _report_object_exists(
    object_key: str,
    s3_client: Any = None,
    bucket_name: str = "",
    local_dir: str | Path | None = None,
) -> bool:
    """Check whether a previously completed report artefact still exists in storage."""
    if local_dir is not None:
        try:
            return _resolve_safe_local_path(local_dir, object_key).is_file()
        except ValueError:
            return False
    if s3_client is not None and bucket_name:
        try:
            s3_client.head_object(Bucket=bucket_name, Key=object_key)
            return True
        except (BotoCoreError, ClientError):
            return False
    return False


def _persist_report_bytes(
    object_key: str,
    content: bytes,
    content_type: str,
    s3_client: Any = None,
    bucket_name: str = "",
    local_dir: str | Path | None = None,
) -> None:
    """Write report bytes to local PV directory (K8s) or S3 bucket (LocalStack)."""
    if local_dir is not None:
        target = _resolve_safe_local_path(local_dir, object_key)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
        return
    if s3_client is None or not bucket_name:
        raise ValueError("Either local_dir or (s3_client and bucket_name) must be provided")
    s3_client.put_object(Bucket=bucket_name, Key=object_key, Body=content, ContentType=content_type)


def process_report_job(
    payload: dict[str, Any],
    database: Database,
    s3_client: Any = None,
    bucket_name: str = "",
    local_dir: str | Path | None = None,
) -> str:
    """Execute a single report generation job and return the relative object key."""
    if not isinstance(payload, dict):
        raise TypeError("Job payload must be a mapping")
    report_id = _validate_safe_id(payload.get("report_id"), "report_id")

    existing = database["reports"].find_one({"report_id": report_id})
    if (
        isinstance(existing, dict)
        and existing.get("status") == "completed"
        and existing.get("object_key")
        and _report_object_exists(str(existing["object_key"]), s3_client, bucket_name, local_dir)
    ):
        return str(existing["object_key"])

    raw_vehicle_id = payload.get("vehicle_id")
    report_type = str(payload.get("report_type", "trip")).lower().strip()
    report_format = str(payload.get("format", "pdf")).lower().strip()
    _update_report_status(database, report_id, "processing")

    try:
        vehicle_id = _validate_safe_id(raw_vehicle_id, "vehicle_id")
        if report_type not in {"trip", "energy"}:
            raise ValueError(f"Unsupported report type: {report_type}")
        if report_format not in {"pdf", "csv"}:
            raise ValueError(f"Unsupported report format: {report_format}")

        from_date, to_date, start_dt, end_dt = parse_date_range(payload.get("from"), payload.get("to"))
        vehicle, trips, sessions = _fetch_report_inputs(database, vehicle_id, report_type, start_dt, end_dt)
        content, content_type = generate_report_bytes(
            report_format, vehicle, trips, report_type=report_type, sessions=sessions,
            from_date=from_date.isoformat() if from_date else None,
            to_date=to_date.isoformat() if to_date else None,
        )
        file_name = f"{report_id}.{report_format}"
        object_key = f"reports/{vehicle_id}/{file_name}"
        _persist_report_bytes(object_key, content, content_type, s3_client, bucket_name, local_dir)
        _update_report_status(database, report_id, "completed", {
            "vehicle_id": vehicle_id, "report_type": report_type, "format": report_format,
            "object_key": object_key, "content_type": content_type, "file_name": file_name,
            "file_size_bytes": len(content), "completed_at": datetime.now(UTC),
            "failure_reason": None, "next_retry_at": None,
        })
        return object_key
    except Exception as exc:
        _update_report_status(
            database, report_id, "failed", {"failure_reason": str(exc)},
            insert_defaults={
                "vehicle_id": raw_vehicle_id, "report_type": report_type, "format": report_format,
            },
        )
        logger.error("correlation_id=%s event=report_failed reason=%s", report_id, exc)
        raise
