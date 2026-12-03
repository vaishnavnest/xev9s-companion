from datetime import datetime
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
    NotificationDeleteManyRequest,
    NotificationDeleteManyResponse,
    NotificationListResponse,
    NotificationReadAllRequest,
    NotificationReadAllResponse,
    NotificationReadUpdate,
    NotificationResponse,
    UnreadCountResponse,
)
from backend.app.services.notification_service import NotificationService
from fastapi import APIRouter, Body, Depends, HTTPException, Query, Request, status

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
    sort: Annotated[str, Query()] = "-created_at",
    category: Annotated[str | None, Query()] = None,
    from_time: Annotated[datetime | None, Query(alias="from")] = None,
    to_time: Annotated[datetime | None, Query(alias="to")] = None,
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
            sort=sort,
            category=category,
            from_time=from_time,
            to_time=to_time,
        )
    except (VehicleAccessDeniedError, ValueError) as error:
        handle_notification_error(error)


@router.get("/unread-count", response_model=UnreadCountResponse)
def get_unread_notification_count(
    request: Request,
    vehicle_id: Annotated[str | None, Query()] = None,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve unread notification count for the authenticated user."""
    service = get_notification_service(request)
    try:
        count = service.get_unread_count(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
        )
        return UnreadCountResponse(unread_count=count)
    except (VehicleAccessDeniedError, ValueError) as error:
        handle_notification_error(error)


@router.post("/read-all", response_model=NotificationReadAllResponse)
def mark_all_notifications_read(
    request: Request,
    payload: NotificationReadAllRequest | None = Body(default=None),
    current_user: dict = Depends(get_current_user),
):
    """Mark all unread notifications for the authenticated user as read."""
    service = get_notification_service(request)
    try:
        updated_count = service.mark_all_read(
            user_id=current_user["id"],
            vehicle_id=payload.vehicle_id if payload is not None else None,
        )
        return NotificationReadAllResponse(updated_count=updated_count)
    except (VehicleAccessDeniedError, ValueError) as error:
        handle_notification_error(error)


@router.post("/delete", response_model=NotificationDeleteManyResponse)
def delete_many_notifications(
    payload: NotificationDeleteManyRequest,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Delete multiple user-owned notifications by ID."""
    service = get_notification_service(request)
    try:
        deleted_count = service.delete_notifications(
            user_id=current_user["id"],
            notification_ids=payload.notification_ids,
        )
        return NotificationDeleteManyResponse(deleted_count=deleted_count)
    except ValueError as error:
        handle_notification_error(error)


@router.get("/{notification_id}", response_model=NotificationResponse)
def get_notification(
    notification_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve a single user-owned notification by ID."""
    service = get_notification_service(request)
    try:
        return service.get_notification(
            user_id=current_user["id"],
            notification_id=notification_id,
        )
    except (NotificationNotFoundError, ValueError) as error:
        handle_notification_error(error)


@router.patch("/{notification_id}", response_model=NotificationResponse)
def update_notification_read_status(
    notification_id: str,
    payload: NotificationReadUpdate,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Set a user-owned notification's read/unread status."""
    service = get_notification_service(request)
    try:
        return service.set_notification_read(
            user_id=current_user["id"],
            notification_id=notification_id,
            is_read=bool(payload.read),
        )
    except (NotificationNotFoundError, ValueError) as error:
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


@router.delete("/{notification_id}")
def delete_notification(
    notification_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Delete a single user-owned notification by ID."""
    service = get_notification_service(request)
    try:
        service.delete_notification(
            user_id=current_user["id"],
            notification_id=notification_id,
        )
        return {"deleted": True, "notification_id": notification_id}
    except (NotificationNotFoundError, ValueError) as error:
        handle_notification_error(error)
