"""Report job processor: reads MongoDB data, generates files, stores to S3 or local PV."""

import logging
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

from pymongo.database import Database

from analytics import parse_date_range
from generator import generate_report_bytes

logger = logging.getLogger("report-worker")


def _update_report_status(
    database: Database,
    report_id: str,
    status: str,
    extra_fields: dict[str, Any] | None = None,
) -> None:
    """Update report job status and metadata in MongoDB using lowercase OpenAPI statuses."""
    update_doc: dict[str, Any] = {
        "status": status,
        "updated_at": datetime.now(UTC),
    }
    if extra_fields:
        update_doc.update(extra_fields)

    database["reports"].update_one(
        {"report_id": report_id},
        {"$set": update_doc},
        upsert=True,
    )


def _fetch_report_inputs(
    database: Database,
    vehicle_id: str,
    report_type: str,
    start_dt: datetime | None,
    end_dt: datetime | None,
) -> tuple[dict[str, Any], list[dict[str, Any]], list[dict[str, Any]]]:
    """Retrieve vehicle record, completed trips, and charging sessions in range."""
    vehicle = database["vehicles"].find_one({"vehicle_id": vehicle_id})
    if vehicle is None:
        raise ValueError(f"Vehicle not found: {vehicle_id}")

    trip_query: dict[str, Any] = {"vehicle_id": vehicle_id, "status": "completed"}
    if start_dt is not None and end_dt is not None:
        trip_query["started_at"] = {"$gte": start_dt, "$lt": end_dt}
    trips = list(database["trips"].find(trip_query).sort("started_at", 1))

    sessions: list[dict[str, Any]] = []
    if report_type == "energy":
        session_query: dict[str, Any] = {"vehicle_id": vehicle_id}
        if start_dt is not None and end_dt is not None:
            session_query["started_at"] = {"$gte": start_dt, "$lt": end_dt}
        sessions = list(
            database["charging_sessions"].find(session_query).sort("started_at", 1)
        )

    return vehicle, trips, sessions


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
        target = Path(local_dir) / object_key
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
        return
    if s3_client is None or not bucket_name:
        raise ValueError("Either local_dir or (s3_client and bucket_name) must be provided")
    s3_client.put_object(
        Bucket=bucket_name,
        Key=object_key,
        Body=content,
        ContentType=content_type,
    )


def process_report_job(
    payload: dict[str, Any],
    database: Database,
    s3_client: Any = None,
    bucket_name: str = "",
    local_dir: str | Path | None = None,
) -> str:
    """Execute a single report generation job and return the relative object key."""
    report_id = payload.get("report_id")
    vehicle_id = payload.get("vehicle_id")
    report_type = str(payload.get("report_type", "trip")).lower().strip()
    report_format = str(payload.get("format", "pdf")).lower().strip()
    from_str = payload.get("from")
    to_str = payload.get("to")

    if not report_id or not vehicle_id:
        raise ValueError("Job payload must include 'report_id' and 'vehicle_id'")
    if report_type not in {"trip", "energy"}:
        raise ValueError(f"Unsupported report type: {report_type}")
    if report_format not in {"pdf", "csv"}:
        raise ValueError(f"Unsupported report format: {report_format}")

    from_date, to_date, start_dt, end_dt = parse_date_range(from_str, to_str)

    existing = database["reports"].find_one({"report_id": report_id})
    if (
        isinstance(existing, dict)
        and existing.get("status") == "completed"
        and existing.get("object_key")
    ):
        return str(existing["object_key"])

    _update_report_status(database, report_id, "processing")

    try:
        vehicle, trips, sessions = _fetch_report_inputs(
            database, vehicle_id, report_type, start_dt, end_dt
        )
        content, content_type = generate_report_bytes(
            report_format,
            vehicle,
            trips,
            report_type=report_type,
            sessions=sessions,
            from_date=from_date.isoformat() if from_date else None,
            to_date=to_date.isoformat() if to_date else None,
        )
        file_name = f"{report_id}.{report_format}"
        object_key = f"reports/{vehicle_id}/{file_name}"

        s3_client.put_object(
            Bucket=bucket_name,
            Key=object_key,
            Body=content,
            ContentType=content_type,
        )
        content, content_type = generate_report_bytes(report_format, vehicle, trips, report_type)
        object_key = f"reports/{vehicle_id}/{report_id}.{report_format}"
        _persist_report_bytes(object_key, content, content_type, s3_client, bucket_name, local_dir)

        _update_report_status(
            database,
            report_id,
            "completed",
            {
                "vehicle_id": vehicle_id,
                "report_type": report_type,
                "format": report_format,
                "object_key": object_key,
                "content_type": content_type,
                "file_name": file_name,
                "file_size_bytes": len(content),
                "completed_at": datetime.now(UTC),
                "failure_reason": None,
            },
        )
        return object_key

    except Exception as exc:
        _update_report_status(
            database,
            report_id,
            "failed",
            {
                "vehicle_id": vehicle_id,
                "report_type": report_type,
                "format": report_format,
                "failure_reason": str(exc),
            },
        )
        logger.error("correlation_id=%s event=report_failed reason=%s", report_id, exc)
        raise
