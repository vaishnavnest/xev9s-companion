import logging
from collections.abc import Callable
from datetime import datetime
from typing import Any

from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.notification import NotificationEventType
from backend.app.services.notification_query_mixin import NotificationQueryMixin

logger = logging.getLogger(__name__)


class NotificationService(NotificationQueryMixin):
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
