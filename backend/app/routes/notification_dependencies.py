from backend.app.core.exceptions import (
    NotificationNotFoundError,
    VehicleAccessDeniedError,
)
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.services.notification_service import NotificationService
from fastapi import HTTPException, Request, status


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
