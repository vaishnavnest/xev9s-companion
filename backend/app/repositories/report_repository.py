from datetime import UTC, date, datetime
from typing import Any

from backend.app.models.report import create_report_document
from backend.app.repositories.history_query_helpers import (
    normalize_utc_timestamps,
    paginate_collection,
    parse_sort_spec,
)
from backend.app.schemas.report import ReportFormat, ReportStatus, ReportType
from pymongo import ReturnDocument
from pymongo.collection import Collection

ALLOWED_REPORT_SORT_FIELDS = frozenset({
    "requested_at",
    "completed_at",
    "status",
    "report_type",
    "format",
})

_TS_FIELDS = ("requested_at", "completed_at", "updated_at")


class ReportRepository:
    """Handles MongoDB persistence for report metadata."""

    def __init__(self, collection: Collection) -> None:
        self.collection = collection

    def create_report(
        self,
        user_id: str,
        vehicle_id: str,
        report_type: ReportType,
        report_format: ReportFormat,
        from_date: date,
        to_date: date,
    ) -> dict[str, Any]:
        """Persist a newly requested report record."""
        document = create_report_document(
            user_id=user_id,
            vehicle_id=vehicle_id,
            report_type=report_type,
            report_format=report_format,
            from_date=from_date,
            to_date=to_date,
        )
        self.collection.insert_one(document)
        return document

    def get_report_by_id(self, report_id: str) -> dict[str, Any] | None:
        """Retrieve a report metadata document by its unique identifier."""
        doc = self.collection.find_one({"report_id": report_id}, {"_id": 0})
        return normalize_utc_timestamps(doc, _TS_FIELDS)

    def mark_dispatch_failed(
        self,
        report_id: str,
        reason: str,
    ) -> dict[str, Any] | None:
        """Mark a report as failed when queue dispatch fails."""
        now = datetime.now(UTC)
        doc = self.collection.find_one_and_update(
            {"report_id": report_id, "status": ReportStatus.REQUESTED.value},
            {
                "$set": {
                    "status": ReportStatus.FAILED.value,
                    "failure_reason": reason,
                    "updated_at": now,
                }
            },
            projection={"_id": 0},
            return_document=ReturnDocument.AFTER,
        )
        return normalize_utc_timestamps(doc, _TS_FIELDS)

    def list_reports(
        self,
        user_id: str,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-requested_at",
        vehicle_id: str | None = None,
        status: ReportStatus | str | None = None,
    ) -> tuple[list[dict[str, Any]], int]:
        """Query paginated reports scoped to the authenticated user."""
        query: dict[str, Any] = {"user_id": user_id}
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        if status is not None:
            query["status"] = (
                status.value if isinstance(status, ReportStatus) else status
            )

        sort_field, sort_direction = parse_sort_spec(sort, ALLOWED_REPORT_SORT_FIELDS)
        docs, total_items = paginate_collection(
            self.collection, query, {"_id": 0}, sort_field, sort_direction, page, page_size
        )
        normalized = [
            normalize_utc_timestamps(doc, _TS_FIELDS)
            for doc in docs
            if doc is not None
        ]
        return [doc for doc in normalized if doc is not None], total_items
