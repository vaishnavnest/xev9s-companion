import asyncio
import logging
from collections.abc import Callable
from datetime import datetime
from typing import Any

from backend.app.communication.websocket_manager import WebSocketManager
from backend.app.communication.websocket_notifications import (
    create_user_notification_callback,
)
from backend.app.repositories.command_repository import CommandRepository
from backend.app.repositories.notification_repository import NotificationRepository
from backend.app.repositories.user_preferences_repository import (
    UserPreferencesRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.charging_event import ChargingEventType
from backend.app.schemas.command import CommandStatus
from backend.app.schemas.notification import NotificationEventType
from backend.app.services.notification_service import NotificationService
from backend.app.services.telemetry_notification_evaluator import (
    TelemetryNotificationEvaluator,
)
from pymongo.database import Database

logger = logging.getLogger(__name__)

_CHARGING_EVENT_MAP = {
    ChargingEventType.CHARGING_STARTED.value: (
        NotificationEventType.CHARGING_STARTED,
        "Charging started.",
    ),
    ChargingEventType.COMPLETED.value: (
        NotificationEventType.CHARGING_COMPLETED,
        "Charging completed.",
    ),
    ChargingEventType.INTERRUPTED.value: (
        NotificationEventType.CHARGING_INTERRUPTED,
        "Charging was interrupted.",
    ),
    ChargingEventType.DISCONNECTED.value: (
        NotificationEventType.CHARGING_INTERRUPTED,
        "Charging was interrupted.",
    ),
}


def create_notification_service(
    database: Database,
    vehicle_repository: VehicleRepository,
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
) -> NotificationService:
    """Instantiate NotificationService wired to MongoDB and WebSocketManager."""
    repository = NotificationRepository(database["notifications"])
    prefs_repo = UserPreferencesRepository(database["user_preferences"])
    ws_callback = create_user_notification_callback(websocket_manager, event_loop)
    return NotificationService(repository, vehicle_repository, ws_callback, prefs_repo)


def _invoke_ws_callback(
    ws_callback: Callable[[dict[str, Any]], None], payload: dict[str, Any], context: str
) -> None:
    """Invoke a WebSocket callback without blocking notification persistence."""
    try:
        ws_callback(payload)
    except Exception:
        logger.exception("WebSocket %s callback failed", context)


def wrap_charging_callback(
    ws_callback: Callable[[dict[str, Any]], None],
    notification_service: NotificationService,
) -> Callable[[dict[str, Any]], None]:
    """Emit charging notifications after persistence alongside WS broadcast."""

    def handle(update: dict[str, Any]) -> None:
        _invoke_ws_callback(ws_callback, update, "charging")
        event = update.get("event") or {}
        event_type = event.get("event_type")
        mapping = _CHARGING_EVENT_MAP.get(event_type)
        if mapping is None:
            return
        notif_type, message = mapping
        session_id = event.get("session_id") or event.get("event_id")
        if event_type in {
            ChargingEventType.INTERRUPTED.value,
            ChargingEventType.DISCONNECTED.value,
        }:
            dedup_key = f"charging_interrupted:{session_id}"
        else:
            dedup_key = f"{notif_type.value}:{session_id}"
        raw_ts = event.get("timestamp")
        created_at = (
            datetime.fromisoformat(raw_ts) if isinstance(raw_ts, str) else raw_ts
        )
        notification_service.notify_vehicle_event(
            vehicle_id=update["vehicle_id"],
            event_type=notif_type,
            message=message,
            dedup_key=dedup_key,
            created_at=created_at,
            metadata={"session_id": event.get("session_id")},
        )

    return handle


def wrap_trip_callback(
    ws_callback: Callable[[dict[str, Any]], None],
    notification_service: NotificationService,
) -> Callable[[dict[str, Any]], None]:
    """Emit trip-completed notifications alongside WS broadcast."""

    def handle(trip: dict[str, Any]) -> None:
        _invoke_ws_callback(ws_callback, trip, "trip")
        trip_id = trip["trip_id"]
        notification_service.notify_vehicle_event(
            vehicle_id=trip["vehicle_id"],
            event_type=NotificationEventType.TRIP_COMPLETED,
            message="Trip completed.",
            dedup_key=f"trip_completed:{trip_id}",
            created_at=trip.get("ended_at"),
            metadata={
                "trip_id": trip_id,
                "distance_km": trip.get("distance_km"),
            },
        )

    return handle


def wrap_command_callback(
    ws_callback: Callable[[dict[str, Any]], None],
    notification_service: NotificationService,
    command_repository: CommandRepository,
) -> Callable[[dict[str, Any]], None]:
    """Emit command failure/timeout notifications to the initiating user."""

    def handle(command_event: dict[str, Any]) -> None:
        _invoke_ws_callback(ws_callback, command_event, "command")
        status_value = command_event.get("status")
        if status_value == CommandStatus.FAILED.value:
            notif_type = NotificationEventType.COMMAND_FAILED
            verb = "failed"
        elif status_value == CommandStatus.TIMED_OUT.value:
            notif_type = NotificationEventType.COMMAND_TIMED_OUT
            verb = "timed out"
        else:
            return

        command_id = command_event["command_id"]
        vehicle_id = command_event["vehicle_id"]
        stored = command_repository.get_command_for_response(command_id, vehicle_id)
        if stored is None or not stored.get("user_id"):
            return

        operation = command_event.get("operation", "command")
        notification_service.notify_user_event(
            user_id=stored["user_id"],
            vehicle_id=vehicle_id,
            event_type=notif_type,
            message=f"Remote {operation} command {verb}.",
            dedup_key=f"{notif_type.value}:{command_id}",
            created_at=command_event.get("completed_at"),
            metadata={
                "command_id": command_id,
                "operation": operation,
                "failure_reason": command_event.get("failure_reason"),
            },
        )

    return handle


def build_notification_hooks(
    database: Database,
    vehicle_repository: VehicleRepository,
    command_repository: CommandRepository,
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
    trip_ws: Callable[[dict[str, Any]], None],
    command_ws: Callable[[dict[str, Any]], None],
    charging_ws: Callable[[dict[str, Any]], None],
) -> tuple[NotificationService, TelemetryNotificationEvaluator, dict[str, Any]]:
    """Create NotificationService, telemetry evaluator, and wrapped callbacks."""
    service = create_notification_service(
        database, vehicle_repository, websocket_manager, event_loop
    )
    evaluator = TelemetryNotificationEvaluator(service)
    callbacks = {
        "trip": wrap_trip_callback(trip_ws, service),
        "command": wrap_command_callback(command_ws, service, command_repository),
        "charging": wrap_charging_callback(charging_ws, service),
    }
    return service, evaluator, callbacks
