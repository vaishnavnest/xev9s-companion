from datetime import UTC, datetime
from typing import Any

from backend.app.models.notification import create_notification_document
from backend.app.repositories.history_query_helpers import (
    build_time_range_filter,
    normalize_utc_timestamps,
    parse_sort_spec,
)
from backend.app.schemas.notification import NotificationEventType
from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.errors import DuplicateKeyError

ALLOWED_NOTIFICATION_SORT_FIELDS = frozenset({
    "created_at",
    "read_at",
    "event_type",
})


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
        from_time: datetime | None = None,
        to_time: datetime | None = None,
        sort: str = "-created_at",
        event_type: NotificationEventType | str | None = None,
    ) -> tuple[list[dict[str, Any]], int]:
        """Query paginated notifications scoped to the authenticated user."""
        query: dict[str, Any] = {"user_id": user_id}
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        if is_read is not None:
            query["is_read"] = is_read
        if event_type is not None:
            query["event_type"] = (
                event_type.value
                if isinstance(event_type, NotificationEventType)
                else event_type
            )
        time_filter = build_time_range_filter(from_time, to_time)
        if time_filter is not None:
            query["created_at"] = time_filter

        sort_field, sort_direction = parse_sort_spec(
            sort, ALLOWED_NOTIFICATION_SORT_FIELDS
        )
        total_items = self.collection.count_documents(query)
        cursor = (
            self.collection.find(query, {"_id": 0})
            .sort([(sort_field, sort_direction)])
            .skip((page - 1) * page_size)
            .limit(page_size)
        )
        docs = [
            normalize_utc_timestamps(doc, ("created_at", "read_at"))
            for doc in cursor
        ]
        return [doc for doc in docs if doc is not None], total_items

    def get_notification_by_id(
        self,
        user_id: str,
        notification_id: str,
        vehicle_id: str | None = None,
    ) -> dict[str, Any] | None:
        """Retrieve a single notification scoped to the authenticated user."""
        query: dict[str, Any] = {
            "notification_id": notification_id,
            "user_id": user_id,
        }
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        doc = self.collection.find_one(query, {"_id": 0})
        return normalize_utc_timestamps(doc, ("created_at", "read_at"))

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
