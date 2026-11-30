from datetime import UTC, datetime
from typing import Any

from backend.app.models.notification import create_notification_document
from backend.app.schemas.notification import NotificationEventType
from pymongo import DESCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.errors import DuplicateKeyError


class NotificationRepository:
    """Handles MongoDB persistence for user notifications."""

    def __init__(self, collection: Collection) -> None:
        self.collection = collection

    def create_notification(
        self,
        user_id: str,
        vehicle_id: str,
        event_type: NotificationEventType,
        message: str,
        dedup_key: str,
        created_at: datetime | None = None,
        metadata: dict[str, Any] | None = None,
    ) -> tuple[dict[str, Any] | None, bool]:
        """Persist a notification idempotently, returning (doc, created)."""
        document = create_notification_document(
            user_id=user_id,
            vehicle_id=vehicle_id,
            event_type=event_type,
            message=message,
            dedup_key=dedup_key,
            created_at=created_at,
            metadata=metadata,
        )
        try:
            self.collection.insert_one(document)
            return document, True
        except DuplicateKeyError:
            return None, False

    def list_notifications(
        self,
        user_id: str,
        page: int = 1,
        page_size: int = 20,
        vehicle_id: str | None = None,
        is_read: bool | None = None,
    ) -> tuple[list[dict[str, Any]], int]:
        """Query paginated notifications scoped to the authenticated user."""
        query: dict[str, Any] = {"user_id": user_id}
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        if is_read is not None:
            query["is_read"] = is_read

        total_items = self.collection.count_documents(query)
        cursor = (
            self.collection.find(query, {"_id": 0})
            .sort([("created_at", DESCENDING)])
            .skip((page - 1) * page_size)
            .limit(page_size)
        )
        return list(cursor), total_items

    def mark_as_read(
        self,
        user_id: str,
        notification_id: str,
    ) -> dict[str, Any] | None:
        """Mark a user-owned notification as read."""
        now = datetime.now(UTC)
        return self.collection.find_one_and_update(
            {
                "notification_id": notification_id,
                "user_id": user_id,
            },
            {
                "$set": {
                    "is_read": True,
                    "read_at": now,
                }
            },
            projection={"_id": 0},
            return_document=ReturnDocument.AFTER,
        )
