from typing import Annotated

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    NotificationNotFoundError,
    VehicleAccessDeniedError,
)
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.notification import (
    NotificationListResponse,
    NotificationResponse,
)
from backend.app.services.notification_service import NotificationService
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status

router = APIRouter(prefix="/notifications", tags=["Notifications"])


def get_notification_service(request: Request) -> NotificationService:
    """Retrieve or instantiate the notification service."""
    if hasattr(request.app.state, "notification_service"):
        return request.app.state.notification_service

    database = request.app.state.database
    return NotificationService(
        notification_repository=NotificationRepository(database["notifications"]),
        vehicle_repository=VehicleRepository(
            database["vehicles"],
            database["user_vehicles"],
        ),
    )


def handle_notification_error(error: Exception) -> None:
    """Translate notification service exceptions into HTTP responses."""
    if isinstance(error, VehicleAccessDeniedError):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=str(error),
        ) from error

    if isinstance(error, NotificationNotFoundError):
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


@router.get("", response_model=NotificationListResponse)
def list_notifications(
    request: Request,
    page: Annotated[int, Query(ge=1)] = 1,
    page_size: Annotated[int, Query(ge=1, le=100)] = 20,
    vehicle_id: Annotated[str | None, Query()] = None,
    is_read: Annotated[bool | None, Query()] = None,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve paginated notifications for the authenticated user."""
    service = get_notification_service(request)
    try:
        return service.list_notifications(
            user_id=current_user["id"],
            page=page,
            page_size=page_size,
            vehicle_id=vehicle_id,
            is_read=is_read,
        )
    except (VehicleAccessDeniedError, ValueError) as error:
        handle_notification_error(error)


@router.patch("/{notification_id}/read", response_model=NotificationResponse)
def mark_notification_read(
    notification_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Mark a user-owned notification as read."""
    service = get_notification_service(request)
    try:
        return service.mark_notification_read(
            user_id=current_user["id"],
            notification_id=notification_id,
        )
    except (NotificationNotFoundError, ValueError) as error:
        handle_notification_error(error)
