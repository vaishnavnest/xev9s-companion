import logging
import math
from collections.abc import Callable
from datetime import datetime
from typing import Any

from backend.app.core.exceptions import (
    NotificationNotFoundError,
    VehicleAccessDeniedError,
)
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.notification import (
    NotificationEventType,
    NotificationListResponse,
    NotificationResponse,
)
from backend.app.schemas.trip import Pagination

logger = logging.getLogger(__name__)


class NotificationService:
    """Coordinate event-to-notification persistence, delivery, and queries."""

    def __init__(
        self,
        notification_repository: NotificationRepository,
        vehicle_repository: VehicleRepository,
        on_notification_created: Callable[[dict[str, Any]], None] | None = None,
    ) -> None:
        self.notification_repository = notification_repository
        self.vehicle_repository = vehicle_repository
        self.on_notification_created = on_notification_created

    def _dispatch_to_users(
        self,
        user_ids: list[str],
        vehicle_id: str,
        event_type: NotificationEventType,
        message: str,
        dedup_key: str,
        created_at: datetime | None = None,
        metadata: dict[str, Any] | None = None,
    ) -> list[dict[str, Any]]:
        """Persist notifications per user and broadcast newly created ones."""
        created_docs: list[dict[str, Any]] = []
        for user_id in dict.fromkeys(user_ids):
            doc, created = self.notification_repository.create_notification(
                user_id=user_id,
                vehicle_id=vehicle_id,
                event_type=event_type,
                message=message,
                dedup_key=dedup_key,
                created_at=created_at,
                metadata=metadata,
            )
            if not created or doc is None:
                continue
            created_docs.append(doc)
            if self.on_notification_created is not None:
                try:
                    self.on_notification_created(doc)
                except Exception:
                    logger.exception(
                        "Failed to dispatch WebSocket notification %s",
                        doc["notification_id"],
                    )
        return created_docs

    def notify_vehicle_event(
        self,
        vehicle_id: str,
        event_type: NotificationEventType,
        message: str,
        dedup_key: str,
        created_at: datetime | None = None,
        metadata: dict[str, Any] | None = None,
    ) -> list[dict[str, Any]]:
        """Send a vehicle-level notification to all active associated users."""
        user_ids = self.vehicle_repository.get_associated_user_ids(vehicle_id)
        if not user_ids:
            return []
        return self._dispatch_to_users(
            user_ids=user_ids,
            vehicle_id=vehicle_id,
            event_type=event_type,
            message=message,
            dedup_key=dedup_key,
            created_at=created_at,
            metadata=metadata,
        )

    def notify_user_event(
        self,
        user_id: str,
        vehicle_id: str,
        event_type: NotificationEventType,
        message: str,
        dedup_key: str,
        created_at: datetime | None = None,
        metadata: dict[str, Any] | None = None,
    ) -> list[dict[str, Any]]:
        """Send a user-scoped notification (e.g., remote command result)."""
        return self._dispatch_to_users(
            user_ids=[user_id],
            vehicle_id=vehicle_id,
            event_type=event_type,
            message=message,
            dedup_key=dedup_key,
            created_at=created_at,
            metadata=metadata,
        )

    def notify_connectivity_lost(
        self, vehicle_id: str, occurred_at: datetime, dedup_key: str | None = None
    ) -> list[dict[str, Any]]:
        """Entry point for Workflow 10 when vehicle connectivity is lost."""
        key = dedup_key or f"connectivity_lost:{vehicle_id}:{occurred_at.isoformat()}"
        return self.notify_vehicle_event(
            vehicle_id=vehicle_id,
            event_type=NotificationEventType.CONNECTIVITY_LOST,
            message=f"Vehicle {vehicle_id} lost connectivity.",
            dedup_key=key,
            created_at=occurred_at,
        )

    def notify_connectivity_restored(
        self, vehicle_id: str, occurred_at: datetime, dedup_key: str | None = None
    ) -> list[dict[str, Any]]:
        """Entry point for Workflow 10 when vehicle connectivity is restored."""
        key = dedup_key or f"connectivity_restored:{vehicle_id}:{occurred_at.isoformat()}"
        return self.notify_vehicle_event(
            vehicle_id=vehicle_id,
            event_type=NotificationEventType.CONNECTIVITY_RESTORED,
            message=f"Vehicle {vehicle_id} connectivity restored.",
            dedup_key=key,
            created_at=occurred_at,
        )

    def list_notifications(
        self,
        user_id: str,
        page: int = 1,
        page_size: int = 20,
        vehicle_id: str | None = None,
        is_read: bool | None = None,
    ) -> NotificationListResponse:
        """Retrieve paginated notifications for the authenticated user."""
        normalized_vehicle_id = vehicle_id.strip() if isinstance(vehicle_id, str) else None
        if normalized_vehicle_id == "":
            raise ValueError("Vehicle identifier cannot be empty")
        if normalized_vehicle_id is not None and not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_vehicle_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")

        items, total_items = self.notification_repository.list_notifications(
            user_id=user_id,
            page=page,
            page_size=page_size,
            vehicle_id=normalized_vehicle_id,
            is_read=is_read,
        )
        total_pages = math.ceil(total_items / page_size) if total_items > 0 else 0
        return NotificationListResponse(
            notifications=[NotificationResponse.model_validate(item) for item in items],
            pagination=Pagination(
                page=page,
                page_size=page_size,
                total_items=total_items,
                total_pages=total_pages,
            ),
        )

    def mark_notification_read(
        self,
        user_id: str,
        notification_id: str,
    ) -> NotificationResponse:
        """Mark a user-owned notification as read."""
        normalized_id = notification_id.strip()
        if not normalized_id:
            raise ValueError("Notification identifier cannot be empty")

        updated = self.notification_repository.mark_as_read(
            user_id=user_id,
            notification_id=normalized_id,
        )
        if updated is None:
            raise NotificationNotFoundError(
                f"Notification {normalized_id} not found"
            )
        return NotificationResponse.model_validate(updated)
