from datetime import UTC, date, datetime
from typing import Any
from uuid import uuid4

from backend.app.schemas.report import ReportFormat, ReportStatus, ReportType

_CONTENT_TYPES = {
    ReportFormat.PDF: "application/pdf",
    ReportFormat.CSV: "text/csv",
}


def create_report_document(
    user_id: str,
    vehicle_id: str,
    report_type: ReportType,
    report_format: ReportFormat,
    from_date: date,
    to_date: date,
    report_id: str | None = None,
) -> dict[str, Any]:
    """Build a MongoDB document for a newly requested report."""
    now = datetime.now(UTC)
    resolved_id = report_id or f"rep_{uuid4().hex[:12]}"
    return {
        "report_id": resolved_id,
        "user_id": user_id,
        "vehicle_id": vehicle_id,
        "report_type": report_type.value,
        "format": report_format.value,
        "from": from_date.isoformat(),
        "to": to_date.isoformat(),
        "status": ReportStatus.REQUESTED.value,
        "requested_at": now,
        "completed_at": None,
        "updated_at": now,
        "failure_reason": None,
        "content_type": _CONTENT_TYPES[report_format],
        "file_name": f"{resolved_id}.{report_format.value}",
        "file_size_bytes": None,
        "object_key": None,
    }
