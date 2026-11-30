from datetime import datetime
from enum import Enum
from typing import Any

from backend.app.schemas.trip import Pagination
from pydantic import BaseModel, ConfigDict, Field


class NotificationEventType(str, Enum):
    """Supported vehicle event types that produce notifications."""

    BATTERY_LOW = "battery_low"
    CHARGING_STARTED = "charging_started"
    CHARGING_COMPLETED = "charging_completed"
    CHARGING_INTERRUPTED = "charging_interrupted"
    VEHICLE_UNLOCKED = "vehicle_unlocked"
    COMMAND_FAILED = "command_failed"
    COMMAND_TIMED_OUT = "command_timed_out"
    CONNECTIVITY_LOST = "connectivity_lost"
    CONNECTIVITY_RESTORED = "connectivity_restored"
    TRIP_COMPLETED = "trip_completed"


class NotificationResponse(BaseModel):
    """User-visible notification returned by the API."""

    model_config = ConfigDict(extra="ignore")

    notification_id: str
    vehicle_id: str
    event_type: NotificationEventType
    message: str
    metadata: dict[str, Any] = Field(default_factory=dict)
    is_read: bool
    read_at: datetime | None = None
    created_at: datetime


class NotificationListResponse(BaseModel):
    """Paginated list of user notifications."""

    model_config = ConfigDict(extra="ignore")

    notifications: list[NotificationResponse]
    pagination: Pagination
