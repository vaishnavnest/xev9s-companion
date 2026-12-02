import math
from typing import Any

from backend.app.core.exceptions import (
    ReportDispatchError,
    ReportNotFoundError,
    ReportNotReadyError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.report_repository import ReportRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.report import (
    CreateReportRequest,
    Report,
    ReportListResponse,
    ReportStatus,
)
from backend.app.schemas.trip import Pagination
from backend.app.services.report_aws import ReportQueueClient, ReportStorageClient


def _to_report_schema(doc: dict[str, Any]) -> Report:
    payload = dict(doc)
    if (
        payload.get("status") == ReportStatus.COMPLETED.value
        and payload.get("report_id")
    ):
        payload["download_url"] = f"/reports/{payload['report_id']}/download"
    else:
        payload["download_url"] = None
    return Report.model_validate(payload)


class ReportService:
    """Coordinate report validation, job dispatch, metadata queries, and download."""

    def __init__(
        self,
        report_repository: ReportRepository,
        vehicle_repository: VehicleRepository,
        queue_client: ReportQueueClient,
        storage_client: ReportStorageClient,
    ) -> None:
        self.report_repository = report_repository
        self.vehicle_repository = vehicle_repository
        self.queue_client = queue_client
        self.storage_client = storage_client

    def create_report(self, user_id: str, request: CreateReportRequest) -> Report:
        """Validate vehicle ownership, persist report metadata, and enqueue job."""
        normalized_vehicle_id = request.vehicle_id.strip()
        if not normalized_vehicle_id:
            raise ValueError("Vehicle identifier cannot be empty")
        if request.from_date > request.to_date:
            raise ValueError("'from' date cannot be after 'to' date")

        if self.vehicle_repository.get_vehicle_by_id(normalized_vehicle_id) is None:
            raise VehicleNotActiveError("Vehicle is not registered")
        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_vehicle_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")

        doc = self.report_repository.create_report(
            user_id=user_id,
            vehicle_id=normalized_vehicle_id,
            report_type=request.report_type,
            report_format=request.format,
            from_date=request.from_date,
            to_date=request.to_date,
        )
        job_payload = {
            "report_id": doc["report_id"],
            "user_id": user_id,
            "vehicle_id": normalized_vehicle_id,
            "report_type": request.report_type.value,
            "format": request.format.value,
            "from": request.from_date.isoformat(),
            "to": request.to_date.isoformat(),
        }
        try:
            self.queue_client.enqueue_report(job_payload)
        except Exception as exc:
            self.report_repository.mark_dispatch_failed(
                doc["report_id"], "Failed to enqueue report generation job"
            )
            raise ReportDispatchError(
                "Report generation queue is currently unavailable"
            ) from exc

        return _to_report_schema(doc)

    def list_reports(
        self,
        user_id: str,
        vehicle_id: str | None = None,
        status: ReportStatus | None = None,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-requested_at",
    ) -> ReportListResponse:
        """List reports requested by the authenticated user."""
        normalized_vehicle_id = (
            vehicle_id.strip() if isinstance(vehicle_id, str) else None
        )
        if normalized_vehicle_id == "":
            raise ValueError("Vehicle identifier cannot be empty")
        if normalized_vehicle_id is not None and not (
            self.vehicle_repository.is_vehicle_associated_with_user(
                user_id, normalized_vehicle_id
            )
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")
        if page < 1:
            raise ValueError("Page must be at least 1")
        if not 1 <= page_size <= 100:
            raise ValueError("Page size must be between 1 and 100")

        docs, total_items = self.report_repository.list_reports(
            user_id=user_id,
            page=page,
            page_size=page_size,
            sort=sort,
            vehicle_id=normalized_vehicle_id,
            status=status,
        )
        total_pages = math.ceil(total_items / page_size) if total_items > 0 else 0
        return ReportListResponse(
            reports=[_to_report_schema(doc) for doc in docs],
            pagination=Pagination(
                page=page,
                page_size=page_size,
                total_items=total_items,
                total_pages=total_pages,
            ),
        )

    def get_report(self, user_id: str, report_id: str) -> Report:
        """Retrieve a single user-owned report's status and metadata."""
        normalized_id = report_id.strip()
        if not normalized_id:
            raise ValueError("Report identifier cannot be empty")

        doc = self.report_repository.get_report_by_id(normalized_id)
        if doc is None:
            raise ReportNotFoundError(f"Report {normalized_id} not found")
        if doc.get("user_id") != user_id:
            raise VehicleAccessDeniedError("You do not have access to this report")

        return _to_report_schema(doc)

    def download_report(self, user_id: str, report_id: str) -> tuple[bytes, str, str]:
        """Retrieve generated report bytes when status is completed."""
        report = self.get_report(user_id, report_id)
        if report.status != ReportStatus.COMPLETED or not report.object_key:
            raise ReportNotReadyError(
                "REPORT_NOT_READY: Report is not ready for download"
            )

        content = self.storage_client.download_bytes(report.object_key)
        content_type = report.content_type or (
            "application/pdf" if report.format.value == "pdf" else "text/csv"
        )
        file_name = report.file_name or f"{report.report_id}.{report.format.value}"
        return content, content_type, file_name
