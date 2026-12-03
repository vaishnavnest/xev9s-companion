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

NOTIFICATION_CATEGORY_EVENT_TYPES: dict[str, list[str]] = {
    "BATTERY": [NotificationEventType.BATTERY_LOW.value],
    "CHARGING": [
        NotificationEventType.CHARGING_STARTED.value,
        NotificationEventType.CHARGING_COMPLETED.value,
        NotificationEventType.CHARGING_INTERRUPTED.value,
    ],
    "VEHICLE": [
        NotificationEventType.VEHICLE_UNLOCKED.value,
        NotificationEventType.TRIP_COMPLETED.value,
    ],
    "REMOTE_OPERATION": [
        NotificationEventType.COMMAND_FAILED.value,
        NotificationEventType.COMMAND_TIMED_OUT.value,
    ],
    "CONNECTIVITY": [
        NotificationEventType.CONNECTIVITY_LOST.value,
        NotificationEventType.CONNECTIVITY_RESTORED.value,
    ],
}


class NotificationService:
    """Coordinate event-to-notification persistence, delivery, and queries."""

    def __init__(
        self,
        notification_repository: NotificationRepository,
        vehicle_repository: VehicleRepository,
        on_notification_created: Callable[[dict[str, Any]], None] | None = None,
        user_preferences_repository: Any = None,
    ) -> None:
        self.notification_repository = notification_repository
        self.vehicle_repository = vehicle_repository
        self.on_notification_created = on_notification_created
        self.user_preferences_repository = user_preferences_repository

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
        prefs_repo = self.user_preferences_repository
        for user_id in dict.fromkeys(user_ids):
            if prefs_repo is not None and not prefs_repo.is_event_enabled(
                user_id, event_type
            ):
                continue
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

    def _normalize_and_authorize_vehicle(
        self,
        user_id: str,
        vehicle_id: str | None,
    ) -> str | None:
        """Normalize an optional vehicle_id and verify user association."""
        normalized_vehicle_id = (
            vehicle_id.strip() if isinstance(vehicle_id, str) else None
        )
        if normalized_vehicle_id == "":
            raise ValueError("Vehicle identifier cannot be empty")
        if (
            normalized_vehicle_id is not None
            and not self.vehicle_repository.is_vehicle_associated_with_user(
                user_id, normalized_vehicle_id
            )
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")
        return normalized_vehicle_id

    @staticmethod
    def _normalize_notification_id(notification_id: str) -> str:
        """Validate and trim a notification identifier."""
        normalized_id = notification_id.strip()
        if not normalized_id:
            raise ValueError("Notification identifier cannot be empty")
        return normalized_id

    def list_notifications(
        self,
        user_id: str,
        page: int = 1,
        page_size: int = 20,
        vehicle_id: str | None = None,
        is_read: bool | None = None,
        sort: str = "-created_at",
        category: str | None = None,
        from_time: datetime | None = None,
        to_time: datetime | None = None,
    ) -> NotificationListResponse:
        """Retrieve paginated notifications for the authenticated user."""
        normalized_vehicle_id = self._normalize_and_authorize_vehicle(
            user_id, vehicle_id
        )
        if from_time is not None and to_time is not None and from_time > to_time:
            raise ValueError("'from' must be earlier than or equal to 'to'")

        event_types: list[str] | None = None
        if category is not None and category.strip():
            normalized_cat = category.strip().upper()
            event_types = NOTIFICATION_CATEGORY_EVENT_TYPES.get(normalized_cat)
            if event_types is None:
                raise ValueError(f"Unsupported notification category: {category}")

        items, total_items = self.notification_repository.list_notifications(
            user_id=user_id,
            page=page,
            page_size=page_size,
            vehicle_id=normalized_vehicle_id,
            is_read=is_read,
            from_time=from_time,
            to_time=to_time,
            sort=sort,
            event_types=event_types,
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

    def get_unread_count(
        self,
        user_id: str,
        vehicle_id: str | None = None,
    ) -> int:
        """Return count of unread notifications for the authenticated user."""
        normalized_vehicle_id = self._normalize_and_authorize_vehicle(
            user_id, vehicle_id
        )
        return self.notification_repository.count_unread(
            user_id=user_id,
            vehicle_id=normalized_vehicle_id,
        )

    def mark_all_read(
        self,
        user_id: str,
        vehicle_id: str | None = None,
    ) -> int:
        """Mark all unread notifications for the user as read."""
        normalized_vehicle_id = self._normalize_and_authorize_vehicle(
            user_id, vehicle_id
        )
        return self.notification_repository.mark_all_as_read(
            user_id=user_id,
            vehicle_id=normalized_vehicle_id,
        )

    def get_notification(
        self,
        user_id: str,
        notification_id: str,
    ) -> NotificationResponse:
        """Retrieve a single user-owned notification."""
        normalized_id = self._normalize_notification_id(notification_id)
        doc = self.notification_repository.get_notification_by_id(
            user_id=user_id,
            notification_id=normalized_id,
        )
        if doc is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(doc)

    def set_notification_read(
        self,
        user_id: str,
        notification_id: str,
        is_read: bool,
    ) -> NotificationResponse:
        """Set a user-owned notification's read/unread status."""
        normalized_id = self._normalize_notification_id(notification_id)
        updated = self.notification_repository.set_read_status(
            user_id=user_id,
            notification_id=normalized_id,
            is_read=is_read,
        )
        if updated is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(updated)

    def mark_notification_read(
        self,
        user_id: str,
        notification_id: str,
    ) -> NotificationResponse:
        """Mark a user-owned notification as read."""
        normalized_id = self._normalize_notification_id(notification_id)
        updated = self.notification_repository.mark_as_read(
            user_id=user_id,
            notification_id=normalized_id,
        )
        if updated is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(updated)

    def delete_notification(
        self,
        user_id: str,
        notification_id: str,
    ) -> None:
        """Delete a single user-owned notification."""
        normalized_id = self._normalize_notification_id(notification_id)
        deleted = self.notification_repository.delete_notification(
            user_id=user_id,
            notification_id=normalized_id,
        )
        if not deleted:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")

    def delete_notifications(
        self,
        user_id: str,
        notification_ids: list[str],
    ) -> int:
        """Delete multiple user-owned notifications by ID."""
        cleaned_ids = [
            item.strip() for item in notification_ids if isinstance(item, str) and item.strip()
        ]
        if not cleaned_ids:
            return 0
        return self.notification_repository.delete_notifications(
            user_id=user_id,
            notification_ids=cleaned_ids,
        )
