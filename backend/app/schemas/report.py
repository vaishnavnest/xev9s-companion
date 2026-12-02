from datetime import date, datetime
from enum import Enum

from backend.app.schemas.trip import Pagination
from pydantic import BaseModel, ConfigDict, Field


class ReportType(str, Enum):
    """Supported report categories."""

    TRIP = "trip"
    ENERGY = "energy"


class ReportFormat(str, Enum):
    """Supported report output formats."""

    PDF = "pdf"
    CSV = "csv"


class ReportStatus(str, Enum):
    """Lifecycle statuses for asynchronous report generation."""

    REQUESTED = "requested"
    PROCESSING = "processing"
    COMPLETED = "completed"
    FAILED = "failed"


class CreateReportRequest(BaseModel):
    """Request payload for POST /reports."""

    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    vehicle_id: str = Field(min_length=1, max_length=64)
    report_type: ReportType
    format: ReportFormat
    from_date: date = Field(alias="from")
    to_date: date = Field(alias="to")


class Report(BaseModel):
    """Report metadata and availability status."""

    model_config = ConfigDict(
        populate_by_name=True,
        serialize_by_alias=True,
        extra="ignore",
    )

    report_id: str
    vehicle_id: str
    report_type: ReportType
    format: ReportFormat
    from_date: date = Field(alias="from")
    to_date: date = Field(alias="to")
    status: ReportStatus
    requested_at: datetime
    completed_at: datetime | None = None
    failure_reason: str | None = None
    download_url: str | None = None
    content_type: str | None = None
    file_name: str | None = None
    file_size_bytes: int | None = None
    object_key: str | None = None


class ReportListResponse(BaseModel):
    """Paginated list of user-requested reports."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    reports: list[Report]
    pagination: Pagination
