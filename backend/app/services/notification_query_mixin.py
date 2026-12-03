from datetime import datetime
from typing import Any

from backend.app.core.exceptions import (
    NotificationNotFoundError,
    VehicleAccessDeniedError,
)
from backend.app.schemas.notification import (
    NotificationListResponse,
    NotificationResponse,
)
from backend.app.services.notification_query_helpers import (
    build_notification_list_response,
    resolve_category_event_types,
)


class NotificationQueryMixin:
    """Query and read/delete operations for NotificationService."""

    vehicle_repository: Any
    notification_repository: Any

    def _normalize_and_authorize_vehicle(
        self, user_id: str, vehicle_id: str | None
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
        event_types = resolve_category_event_types(category, from_time, to_time)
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
        return build_notification_list_response(items, page, page_size, total_items)

    def get_unread_count(self, user_id: str, vehicle_id: str | None = None) -> int:
        """Return count of unread notifications for the authenticated user."""
        normalized_vehicle_id = self._normalize_and_authorize_vehicle(
            user_id, vehicle_id
        )
        return self.notification_repository.count_unread(
            user_id=user_id, vehicle_id=normalized_vehicle_id
        )

    def mark_all_read(self, user_id: str, vehicle_id: str | None = None) -> int:
        """Mark all unread notifications for the user as read."""
        normalized_vehicle_id = self._normalize_and_authorize_vehicle(
            user_id, vehicle_id
        )
        return self.notification_repository.mark_all_as_read(
            user_id=user_id, vehicle_id=normalized_vehicle_id
        )

    def get_notification(
        self, user_id: str, notification_id: str
    ) -> NotificationResponse:
        """Retrieve a single user-owned notification."""
        normalized_id = self._normalize_notification_id(notification_id)
        doc = self.notification_repository.get_notification_by_id(
            user_id=user_id, notification_id=normalized_id
        )
        if doc is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(doc)

    def set_notification_read(
        self, user_id: str, notification_id: str, is_read: bool
    ) -> NotificationResponse:
        """Set a user-owned notification's read/unread status."""
        normalized_id = self._normalize_notification_id(notification_id)
        updated = self.notification_repository.set_read_status(
            user_id=user_id, notification_id=normalized_id, is_read=is_read
        )
        if updated is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(updated)

    def mark_notification_read(
        self, user_id: str, notification_id: str
    ) -> NotificationResponse:
        """Mark a user-owned notification as read."""
        normalized_id = self._normalize_notification_id(notification_id)
        updated = self.notification_repository.mark_as_read(
            user_id=user_id, notification_id=normalized_id
        )
        if updated is None:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")
        return NotificationResponse.model_validate(updated)

    def delete_notification(self, user_id: str, notification_id: str) -> None:
        """Delete a single user-owned notification."""
        normalized_id = self._normalize_notification_id(notification_id)
        deleted = self.notification_repository.delete_notification(
            user_id=user_id, notification_id=normalized_id
        )
        if not deleted:
            raise NotificationNotFoundError(f"Notification {normalized_id} not found")

    def delete_notifications(
        self, user_id: str, notification_ids: list[str]
    ) -> int:
        """Delete multiple user-owned notifications by ID."""
        cleaned_ids = [
            item.strip()
            for item in notification_ids
            if isinstance(item, str) and item.strip()
        ]
        if not cleaned_ids:
            return 0
        return self.notification_repository.delete_notifications(
            user_id=user_id, notification_ids=cleaned_ids
        )
