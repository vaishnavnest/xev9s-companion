from datetime import date
from typing import Annotated

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.trip_repository import TripRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.analytics import AnalyticsResponse, Period
from backend.app.services.analytics_calculations import validate_period_dates
from backend.app.services.analytics_service import AnalyticsService
from fastapi import APIRouter, Depends, HTTPException, Path, Query, Request, status

router = APIRouter(
    prefix="/vehicles/{vehicleId}/analytics",
    tags=["Analytics"],
)


def get_analytics_service(request: Request) -> AnalyticsService:
    """Retrieve or lazily instantiate the analytics service."""
    if hasattr(request.app.state, "analytics_service"):
        return request.app.state.analytics_service

    database = request.app.state.database
    trip_repo = TripRepository(database["trips"])
    vehicle_repo = VehicleRepository(
        database["vehicles"],
        database["user_vehicles"],
    )
    service = AnalyticsService(
        trip_repository=trip_repo,
        vehicle_repository=vehicle_repo,
    )
    request.app.state.analytics_service = service
    return service


def handle_analytics_error(error: Exception) -> None:
    """Translate analytics service errors into HTTP responses."""
    if isinstance(error, VehicleAccessDeniedError):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=str(error),
        ) from error

    if isinstance(error, VehicleNotActiveError):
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


@router.get(
    "/summary",
    response_model=AnalyticsResponse,
    operation_id="getAnalyticsSummary",
    status_code=status.HTTP_200_OK,
)
def get_analytics_summary(
    vehicle_id: Annotated[str, Path(alias="vehicleId")],
    request: Request,
    period: Annotated[Period, Query()],
    from_date: Annotated[date | None, Query(alias="from")] = None,
    to_date: Annotated[date | None, Query(alias="to")] = None,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve driving and energy analytics summary for an associated vehicle."""
    service = get_analytics_service(request)
    try:
        validate_period_dates(period, from_date, to_date)
        return service.get_summary(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            period=period,
            from_date=from_date,
            to_date=to_date,
            request_id=request.headers.get("X-Request-Id"),
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        ValueError,
    ) as error:
        handle_analytics_error(error)
