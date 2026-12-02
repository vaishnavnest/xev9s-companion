from datetime import datetime
from enum import Enum
from typing import Annotated

from backend.app.schemas.charging_event import ChargingEventType
from backend.app.schemas.charging_session import ChargingSessionResponse
from backend.app.schemas.command import CommandResponse
from backend.app.schemas.notification import NotificationResponse
from backend.app.schemas.telemetry import TelemetryResponse
from backend.app.schemas.trip import Pagination, Trip, TripDetail
from pydantic import BaseModel, ConfigDict


class HistoryCategory(str, Enum):
    """Supported historical vehicle data categories."""

    TELEMETRY = "telemetry"
    CHARGING_SESSIONS = "charging_sessions"
    TRIPS = "trips"
    COMMANDS = "commands"
    NOTIFICATIONS = "notifications"
    VEHICLE_EVENTS = "vehicle_events"


class TelemetryHistoryItem(TelemetryResponse):
    """Telemetry record enriched with its stringified MongoDB identifier."""

    record_id: str | None = None


class VehicleEventResponse(BaseModel):
    """Persisted vehicle lifecycle event (e.g., charging events)."""

    model_config = ConfigDict(extra="ignore")

    event_id: str
    vehicle_id: str
    session_id: str | None = None
    event_type: ChargingEventType
    timestamp: datetime
    battery_percentage: float | None = None
    charging_power_kw: float | None = None
    target_percentage: float | None = None
    interruption_reason: str | None = None
    processed_at: datetime | None = None


HistoryRecord = Annotated[
    TelemetryHistoryItem
    | ChargingSessionResponse
    | Trip
    | CommandResponse
    | NotificationResponse
    | VehicleEventResponse,
    ...,
]

HistoryDetailRecord = Annotated[
    TelemetryHistoryItem
    | ChargingSessionResponse
    | TripDetail
    | CommandResponse
    | NotificationResponse
    | VehicleEventResponse,
    ...,
]


class HistoryListResponse(BaseModel):
    """Paginated unified historical data response."""

    model_config = ConfigDict(extra="ignore")

    category: HistoryCategory
    vehicle_id: str
    records: list[HistoryRecord]
    pagination: Pagination


class HistoryDetailResponse(BaseModel):
    """Individual historical record detail response."""

    model_config = ConfigDict(extra="ignore")

    category: HistoryCategory
    vehicle_id: str
    record: HistoryDetailRecord
