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

NOTIFICATION_SORT_ALIASES = {
    "occurredAt": "created_at",
    "occurred_at": "created_at",
    "createdAt": "created_at",
    "readAt": "read_at",
    "eventType": "event_type",
}


def _normalize_notification_sort(sort: str) -> str:
    prefix = "-" if sort.startswith("-") else ""
    field = sort[1:] if prefix else sort
    return f"{prefix}{NOTIFICATION_SORT_ALIASES.get(field, field)}"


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
        event_types: list[str] | None = None,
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
        elif event_types is not None:
            query["event_type"] = {"$in": event_types}
        time_filter = build_time_range_filter(from_time, to_time)
        if time_filter is not None:
            query["created_at"] = time_filter

        sort_field, sort_direction = parse_sort_spec(
            _normalize_notification_sort(sort), ALLOWED_NOTIFICATION_SORT_FIELDS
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
        return self.set_read_status(
            user_id=user_id,
            notification_id=notification_id,
            is_read=True,
        )

    def set_read_status(
        self,
        user_id: str,
        notification_id: str,
        is_read: bool,
    ) -> dict[str, Any] | None:
        """Update a user-owned notification's read/unread state."""
        read_at = datetime.now(UTC) if is_read else None
        doc = self.collection.find_one_and_update(
            {
                "notification_id": notification_id,
                "user_id": user_id,
            },
            {
                "$set": {
                    "is_read": is_read,
                    "read_at": read_at,
                }
            },
            projection={"_id": 0},
            return_document=ReturnDocument.AFTER,
        )
        return normalize_utc_timestamps(doc, ("created_at", "read_at"))

    def count_unread(
        self,
        user_id: str,
        vehicle_id: str | None = None,
    ) -> int:
        """Count unread notifications for a user, optionally filtered by vehicle."""
        query: dict[str, Any] = {"user_id": user_id, "is_read": False}
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        return self.collection.count_documents(query)

    def mark_all_as_read(
        self,
        user_id: str,
        vehicle_id: str | None = None,
    ) -> int:
        """Mark all unread notifications for a user as read and return updated count."""
        query: dict[str, Any] = {"user_id": user_id, "is_read": False}
        if vehicle_id is not None:
            query["vehicle_id"] = vehicle_id
        now = datetime.now(UTC)
        result = self.collection.update_many(
            query,
            {"$set": {"is_read": True, "read_at": now}},
        )
        return int(result.modified_count)

    def delete_notification(
        self,
        user_id: str,
        notification_id: str,
    ) -> bool:
        """Delete a single user-owned notification."""
        result = self.collection.delete_one(
            {"notification_id": notification_id, "user_id": user_id}
        )
        return result.deleted_count > 0

    def delete_notifications(
        self,
        user_id: str,
        notification_ids: list[str],
    ) -> int:
        """Delete multiple user-owned notifications by ID and return deleted count."""
        if not notification_ids:
            return 0
        result = self.collection.delete_many(
            {"user_id": user_id, "notification_id": {"$in": notification_ids}}
        )
        return int(result.deleted_count)
