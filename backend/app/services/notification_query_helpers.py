import math
from datetime import datetime
from typing import Any

from backend.app.schemas.notification import (
    NotificationEventType,
    NotificationListResponse,
    NotificationResponse,
)
from backend.app.schemas.trip import Pagination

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


def resolve_category_event_types(
    category: str | None,
    from_time: datetime | None,
    to_time: datetime | None,
) -> list[str] | None:
    """Validate time range and map a notification category to event types."""
    if from_time is not None and to_time is not None and from_time > to_time:
        raise ValueError("'from' must be earlier than or equal to 'to'")

    if category is None or not category.strip():
        return None

    normalized_cat = category.strip().upper()
    event_types = NOTIFICATION_CATEGORY_EVENT_TYPES.get(normalized_cat)
    if event_types is None:
        raise ValueError(f"Unsupported notification category: {category}")
    return event_types


def build_notification_list_response(
    items: list[dict[str, Any]],
    page: int,
    page_size: int,
    total_items: int,
) -> NotificationListResponse:
    """Build a paginated NotificationListResponse."""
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
