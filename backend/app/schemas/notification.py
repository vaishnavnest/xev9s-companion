from datetime import datetime
from enum import Enum
from typing import Any

from backend.app.schemas.trip import Pagination
from pydantic import AliasChoices, BaseModel, ConfigDict, Field, model_validator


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


class UnreadCountResponse(BaseModel):
    """Unread notification count payload."""

    unread_count: int


class NotificationReadAllRequest(BaseModel):
    """Optional scope for marking all notifications as read."""

    model_config = ConfigDict(extra="ignore")

    vehicle_id: str | None = Field(
        default=None,
        validation_alias=AliasChoices("vehicle_id", "vehicleId"),
    )


class NotificationReadAllResponse(BaseModel):
    """Result count for bulk mark-all-read operation."""

    updated_count: int


class NotificationReadUpdate(BaseModel):
    """Payload for setting a notification's read/unread status."""

    model_config = ConfigDict(extra="ignore")

    read: bool | None = Field(
        default=None,
        validation_alias=AliasChoices("read", "is_read", "isRead"),
    )

    @model_validator(mode="after")
    def require_read_flag(self):
        if self.read is None:
            raise ValueError("read flag is required")
        return self


class NotificationDeleteManyRequest(BaseModel):
    """Payload for deleting multiple notifications by ID."""

    model_config = ConfigDict(extra="ignore")

    notification_ids: list[str] = Field(
        validation_alias=AliasChoices("notification_ids", "notificationIds"),
    )


class NotificationDeleteManyResponse(BaseModel):
    """Result count for bulk notification deletion."""

    deleted_count: int
