from datetime import datetime
from typing import Annotated

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    HistoryRecordNotFoundError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.charging_event_repository import (
    ChargingEventRepository,
)
from backend.app.repositories.charging_session_repository import (
    ChargingSessionRepository,
)
from backend.app.repositories.command_repository import CommandRepository
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.trip_repository import TripRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.history import (
    HistoryCategory,
    HistoryDetailResponse,
    HistoryListResponse,
)
from backend.app.services.history_service import HistoryService
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status

router = APIRouter(prefix="/vehicles/{vehicle_id}/history", tags=["History"])


def get_history_service(request: Request) -> HistoryService:
    """Retrieve or instantiate the unified history service."""
    if hasattr(request.app.state, "history_service"):
        return request.app.state.history_service

    database = request.app.state.database
    return HistoryService(
        vehicle_repository=VehicleRepository(
            database["vehicles"], database["user_vehicles"]
        ),
        telemetry_repository=TelemetryRepository(database["vehicle_telemetry"]),
        charging_session_repository=ChargingSessionRepository(
            database["charging_sessions"]
        ),
        trip_repository=TripRepository(database["trips"]),
        command_repository=CommandRepository(database["commands"]),
        notification_repository=NotificationRepository(database["notifications"]),
        charging_event_repository=ChargingEventRepository(database["charging_events"]),
    )


def handle_history_error(error: Exception) -> None:
    """Translate history service exceptions into HTTP responses."""
    if isinstance(error, VehicleAccessDeniedError):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=str(error),
        ) from error

    if isinstance(error, (VehicleNotActiveError, HistoryRecordNotFoundError)):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(error),
        ) from error

    if isinstance(error, ValueError):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(error),
        ) from error

    raise error


@router.get("", response_model=HistoryListResponse, status_code=status.HTTP_200_OK)
def get_vehicle_history(
    vehicle_id: str,
    request: Request,
    category: Annotated[HistoryCategory, Query()],
    from_time: Annotated[datetime | None, Query(alias="from")] = None,
    to_time: Annotated[datetime | None, Query(alias="to")] = None,
    sort: Annotated[str | None, Query()] = None,
    page: Annotated[int, Query(ge=1)] = 1,
    page_size: Annotated[int, Query(ge=1, le=100)] = 20,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve paginated historical records for an owned vehicle by category."""
    service = get_history_service(request)
    try:
        return service.list_history(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            category=category,
            from_time=from_time,
            to_time=to_time,
            sort=sort,
            page=page,
            page_size=page_size,
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        ValueError,
    ) as error:
        handle_history_error(error)


@router.get(
    "/{record_id}",
    response_model=HistoryDetailResponse,
    status_code=status.HTTP_200_OK,
)
def get_vehicle_history_detail(
    vehicle_id: str,
    record_id: str,
    request: Request,
    category: Annotated[HistoryCategory, Query()],
    current_user: dict = Depends(get_current_user),
):
    """Retrieve complete details for a single historical record."""
    service = get_history_service(request)
    try:
        return service.get_history_detail(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            category=category,
            record_id=record_id,
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        HistoryRecordNotFoundError,
        ValueError,
    ) as error:
        handle_history_error(error)
