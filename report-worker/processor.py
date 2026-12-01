"""Report job processor: reads MongoDB data, generates files, stores to S3 or local PV."""

import logging
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

from pymongo.database import Database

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


def _parse_bound(raw_value: Any, end_of_day: bool = False) -> datetime | None:
    """Parse ISO date or datetime filter bound into a UTC datetime."""
    if raw_value is None:
        return None
    if isinstance(raw_value, datetime):
        return raw_value if raw_value.tzinfo else raw_value.replace(tzinfo=UTC)
    text = str(raw_value).strip()
    if not text:
        return None
    if len(text) == 10:
        dt = datetime.fromisoformat(text).replace(tzinfo=UTC)
        return dt + timedelta(days=1) if end_of_day else dt
    parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=UTC)


def _fetch_vehicle_and_trips(
    database: Database,
    vehicle_id: str,
    date_from: Any = None,
    date_to: Any = None,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Retrieve vehicle record and its completed trips within the optional date range."""
    vehicle = database["vehicles"].find_one({"vehicle_id": vehicle_id})
    if vehicle is None:
        raise ValueError(f"Vehicle not found: {vehicle_id}")

    query: dict[str, Any] = {"vehicle_id": vehicle_id, "status": "completed"}
    start_bound = _parse_bound(date_from, end_of_day=False)
    end_bound = _parse_bound(date_to, end_of_day=True)
    if start_bound is not None or end_bound is not None:
        time_filter: dict[str, Any] = {}
        if start_bound is not None:
            time_filter["$gte"] = start_bound
        if end_bound is not None:
            time_filter["$lt" if len(str(date_to).strip()) == 10 else "$lte"] = end_bound
        query["started_at"] = time_filter

    trips = list(database["trips"].find(query).sort("started_at", -1).limit(500))
    return vehicle, trips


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
    report_format = str(payload.get("format", "pdf")).lower().strip()
    report_type = str(payload.get("report_type", "trip")).lower().strip()

    if not report_id or not vehicle_id:
        raise ValueError("Job payload must include 'report_id' and 'vehicle_id'")

    logger.info(
        "correlation_id=%s event=report_processing_started vehicle_id=%s type=%s format=%s",
        report_id,
        vehicle_id,
        report_type,
        report_format,
    )
    _update_report_status(database, report_id, "processing")

    try:
        vehicle, trips = _fetch_vehicle_and_trips(
            database,
            vehicle_id,
            date_from=payload.get("from"),
            date_to=payload.get("to"),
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
                "download_url": f"/reports/{report_id}/download",
                "completed_at": datetime.now(UTC),
                "failure_reason": None,
            },
        )
        logger.info(
            "correlation_id=%s event=report_completed object_key=%s bytes=%d",
            report_id,
            object_key,
            len(content),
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
        logger.error(
            "correlation_id=%s event=report_failed reason=%s",
            report_id,
            str(exc),
        )
        raise
