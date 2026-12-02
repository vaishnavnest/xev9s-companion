from datetime import datetime
from typing import Any

from backend.app.repositories.charging_event_repository import (
    ALLOWED_VEHICLE_EVENT_SORT_FIELDS,
    ChargingEventRepository,
)
from backend.app.repositories.charging_session_repository import (
    ALLOWED_CHARGING_SESSION_SORT_FIELDS,
    CHARGING_SESSION_SORT_FIELD_MAP,
    ChargingSessionRepository,
)
from backend.app.repositories.command_repository import (
    ALLOWED_COMMAND_SORT_FIELDS,
    CommandRepository,
)
from backend.app.repositories.notification_repository import (
    ALLOWED_NOTIFICATION_SORT_FIELDS,
    NotificationRepository,
)
from backend.app.repositories.telemetry_repository import (
    ALLOWED_TELEMETRY_SORT_FIELDS,
    TelemetryRepository,
)
from backend.app.repositories.trip_repository import (
    ALLOWED_TRIP_SORT_FIELDS,
    TRIP_SORT_FIELD_MAP,
    TripRepository,
)
from backend.app.schemas.charging_session import ChargingSessionResponse
from backend.app.schemas.command import CommandResponse
from backend.app.schemas.history import (
    HistoryCategory,
    TelemetryHistoryItem,
    VehicleEventResponse,
)
from backend.app.schemas.notification import NotificationResponse
from backend.app.schemas.trip import Trip, TripDetail, TripStatus

CATEGORY_SORT_CONFIG: dict[
    HistoryCategory, tuple[str, frozenset[str], dict[str, str] | None]
] = {
    HistoryCategory.TELEMETRY: ("-timestamp", ALLOWED_TELEMETRY_SORT_FIELDS, None),
    HistoryCategory.CHARGING_SESSIONS: (
        "-started_at",
        ALLOWED_CHARGING_SESSION_SORT_FIELDS,
        CHARGING_SESSION_SORT_FIELD_MAP,
    ),
    HistoryCategory.TRIPS: (
        "-started_at",
        ALLOWED_TRIP_SORT_FIELDS,
        TRIP_SORT_FIELD_MAP,
    ),
    HistoryCategory.COMMANDS: ("-requested_at", ALLOWED_COMMAND_SORT_FIELDS, None),
    HistoryCategory.NOTIFICATIONS: (
        "-created_at",
        ALLOWED_NOTIFICATION_SORT_FIELDS,
        None,
    ),
    HistoryCategory.VEHICLE_EVENTS: (
        "-timestamp",
        ALLOWED_VEHICLE_EVENT_SORT_FIELDS,
        None,
    ),
}

LIST_MODEL_MAP = {
    HistoryCategory.TELEMETRY: TelemetryHistoryItem,
    HistoryCategory.CHARGING_SESSIONS: ChargingSessionResponse,
    HistoryCategory.TRIPS: Trip,
    HistoryCategory.COMMANDS: CommandResponse,
    HistoryCategory.NOTIFICATIONS: NotificationResponse,
    HistoryCategory.VEHICLE_EVENTS: VehicleEventResponse,
}

DETAIL_MODEL_MAP = {**LIST_MODEL_MAP, HistoryCategory.TRIPS: TripDetail}


def fetch_category_list(
    category: HistoryCategory,
    user_id: str,
    vehicle_id: str,
    page: int,
    page_size: int,
    sort: str,
    from_time: datetime | None,
    to_time: datetime | None,
    telemetry_repo: TelemetryRepository,
    session_repo: ChargingSessionRepository,
    trip_repo: TripRepository,
    command_repo: CommandRepository,
    notification_repo: NotificationRepository,
    event_repo: ChargingEventRepository,
) -> tuple[list[dict[str, Any]], int]:
    """Dispatch paginated historical list query to the category repository."""
    offset = (page - 1) * page_size
    if category == HistoryCategory.TELEMETRY:
        return telemetry_repo.list_telemetry_history(
            vehicle_id, page=page, page_size=page_size, sort=sort,
            from_time=from_time, to_time=to_time,
        )
    if category == HistoryCategory.CHARGING_SESSIONS:
        return session_repo.get_session_history(
            vehicle_id, limit=page_size, offset=offset,
            from_time=from_time, to_time=to_time, sort=sort,
        )
    if category == HistoryCategory.TRIPS:
        return trip_repo.list_trips(
            vehicle_id, page=page, page_size=page_size, sort=sort,
            from_time=from_time, to_time=to_time, status=TripStatus.COMPLETED.value,
        )
    if category == HistoryCategory.COMMANDS:
        return command_repo.list_vehicle_commands(
            vehicle_id, user_id, page=page, page_size=page_size, sort=sort,
            from_time=from_time, to_time=to_time,
        )
    if category == HistoryCategory.NOTIFICATIONS:
        return notification_repo.list_notifications(
            user_id, page=page, page_size=page_size, vehicle_id=vehicle_id,
            from_time=from_time, to_time=to_time, sort=sort,
        )
    return event_repo.list_vehicle_events(
        vehicle_id, page=page, page_size=page_size, sort=sort,
        from_time=from_time, to_time=to_time,
    )


def fetch_category_detail(
    category: HistoryCategory,
    user_id: str,
    vehicle_id: str,
    record_id: str,
    telemetry_repo: TelemetryRepository,
    session_repo: ChargingSessionRepository,
    trip_repo: TripRepository,
    command_repo: CommandRepository,
    notification_repo: NotificationRepository,
    event_repo: ChargingEventRepository,
) -> dict[str, Any] | None:
    """Dispatch single-record historical lookup to the category repository."""
    if category == HistoryCategory.TELEMETRY:
        return telemetry_repo.get_telemetry_by_id(vehicle_id, record_id)
    if category == HistoryCategory.CHARGING_SESSIONS:
        doc = session_repo.get_session(record_id)
        return doc if doc and doc.get("vehicle_id") == vehicle_id else None
    if category == HistoryCategory.TRIPS:
        doc = trip_repo.get_trip_by_id(record_id)
        if (
            doc is None
            or doc.get("vehicle_id") != vehicle_id
            or doc.get("status") != TripStatus.COMPLETED.value
        ):
            return None
        return doc
    if category == HistoryCategory.COMMANDS:
        return command_repo.get_command(vehicle_id, record_id, user_id)
    if category == HistoryCategory.NOTIFICATIONS:
        return notification_repo.get_notification_by_id(
            user_id, record_id, vehicle_id=vehicle_id
        )
    return event_repo.get_vehicle_event(vehicle_id, record_id)
