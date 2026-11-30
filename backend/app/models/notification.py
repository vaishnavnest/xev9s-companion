from datetime import UTC, datetime
from typing import Any
from uuid import uuid4

from backend.app.schemas.notification import NotificationEventType


def create_notification_document(
    user_id: str,
    vehicle_id: str,
    event_type: NotificationEventType,
    message: str,
    dedup_key: str,
    created_at: datetime | None = None,
    metadata: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Build a MongoDB document for a user-visible notification."""
    timestamp = created_at or datetime.now(UTC)

    return {
        "notification_id": str(uuid4()),
        "user_id": user_id,
        "vehicle_id": vehicle_id,
        "event_type": event_type.value,
        "message": message,
        "metadata": metadata or {},
        "dedup_key": dedup_key,
        "is_read": False,
        "read_at": None,
        "created_at": timestamp,
    }
