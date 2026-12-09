from typing import Annotated

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    ReportDispatchError,
    ReportNotFoundError,
    ReportNotReadyError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.core.metrics import REPORTS_SUBMITTED_TOTAL
from backend.app.repositories.report_repository import ReportRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.report import (
    CreateReportRequest,
    Report,
    ReportListResponse,
    ReportStatus,
)
from backend.app.services.report_aws import create_report_aws_clients
from backend.app.services.report_service import ReportService
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status

router = APIRouter(prefix="/reports", tags=["Reports"])


def get_report_service(request: Request) -> ReportService:
    """Retrieve or lazily instantiate the report service."""
    if hasattr(request.app.state, "report_service"):
        return request.app.state.report_service

    database = request.app.state.database
    queue_client, storage_client = create_report_aws_clients()
    service = ReportService(
        report_repository=ReportRepository(database["reports"]),
        vehicle_repository=VehicleRepository(
            database["vehicles"], database["user_vehicles"]
        ),
        queue_client=queue_client,
        storage_client=storage_client,
    )
    request.app.state.report_service = service
    return service


def handle_report_error(error: Exception) -> None:
    """Translate report service exceptions into standard HTTP responses."""
    if isinstance(error, VehicleAccessDeniedError):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, detail=str(error)
        ) from error
    if isinstance(error, (VehicleNotActiveError, ReportNotFoundError)):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail=str(error)
        ) from error
    if isinstance(error, ReportNotReadyError):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT, detail=str(error)
        ) from error
    if isinstance(error, ReportDispatchError):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(error)
        ) from error
    if isinstance(error, ValueError):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail=str(error)
        ) from error
    raise error


@router.post("", response_model=Report, status_code=status.HTTP_202_ACCEPTED)
def create_report(
    payload: CreateReportRequest,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Request asynchronous generation of a PDF or CSV trip/energy report."""
    service = get_report_service(request)
    try:
        report = service.create_report(user_id=current_user["id"], request=payload)
        REPORTS_SUBMITTED_TOTAL.labels(
            report_type=payload.report_type.value, format=payload.format.value
        ).inc()
        return report
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        ReportDispatchError,
        ValueError,
    ) as error:
        handle_report_error(error)


@router.get("", response_model=ReportListResponse, status_code=status.HTTP_200_OK)
def list_reports(
    request: Request,
    vehicle_id: Annotated[str | None, Query()] = None,
    report_status: Annotated[ReportStatus | None, Query(alias="status")] = None,
    page: Annotated[int, Query(ge=1)] = 1,
    page_size: Annotated[int, Query(ge=1, le=100)] = 20,
    sort: Annotated[str, Query()] = "-requested_at",
    current_user: dict = Depends(get_current_user),
):
    """Retrieve a paginated list of reports for the authenticated user."""
    service = get_report_service(request)
    try:
        return service.list_reports(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            status=report_status,
            page=page,
            page_size=page_size,
            sort=sort,
        )
    except (VehicleAccessDeniedError, ValueError) as error:
        handle_report_error(error)


@router.get("/{report_id}", response_model=Report, status_code=status.HTTP_200_OK)
def get_report(
    report_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve status and metadata for a single report."""
    service = get_report_service(request)
    try:
        return service.get_report(user_id=current_user["id"], report_id=report_id)
    except (VehicleAccessDeniedError, ReportNotFoundError, ValueError) as error:
        handle_report_error(error)


@router.get("/{report_id}/download", status_code=status.HTTP_200_OK)
def download_report(
    report_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Stream the generated PDF or CSV report file."""
    service = get_report_service(request)
    try:
        content, content_type, file_name = service.download_report(
            user_id=current_user["id"], report_id=report_id
        )
        return Response(
            content=content,
            media_type=content_type,
            headers={"Content-Disposition": f'attachment; filename="{file_name}"'},
        )
    except (
        VehicleAccessDeniedError,
        ReportNotFoundError,
        ReportNotReadyError,
        ValueError,
    ) as error:
        handle_report_error(error)
