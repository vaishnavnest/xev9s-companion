import asyncio
import logging
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from backend.app.communication.websocket_manager import WebSocketManager
from backend.app.repositories.vehicle_repository_helpers import _extract_connectivity
from backend.app.schemas.telemetry import TelemetryResponse

logger = logging.getLogger(__name__)


def _log_broadcast_error(result: asyncio.Future, message: str) -> None:
    try:
        result.result()
    except Exception:
        logger.exception(message)


def create_command_notification_callback(
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
) -> Callable[[dict[str, Any]], None]:
    """Create a thread-safe callback for command WebSocket updates."""

    def notify(command: dict[str, Any]) -> None:
        requested_at = command["requested_at"]
        completed_at = command.get("completed_at")
        requested_at_iso = (
            requested_at.isoformat()
            if hasattr(requested_at, "isoformat")
            else str(requested_at)
        )
        completed_at_iso = (
            completed_at.isoformat()
            if completed_at is not None and hasattr(completed_at, "isoformat")
            else completed_at
        )
        data = {
            **command,
            "requested_at": requested_at_iso,
            "completed_at": completed_at_iso,
        }
        envelope = {
            "event": "command.updated",
            "vehicle_id": command["vehicle_id"],
            "timestamp": completed_at_iso or requested_at_iso,
            "data": data,
        }
        future = asyncio.run_coroutine_threadsafe(
            websocket_manager.broadcast(command["vehicle_id"], envelope),
            event_loop,
        )
        future.add_done_callback(
            lambda res: _log_broadcast_error(res, "WebSocket command broadcast failed")
        )

    return notify


def create_telemetry_notification_callback(
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
    connectivity_service: Any = None,
) -> Callable[[dict[str, Any]], None]:
    """Create a thread-safe callback for telemetry WebSocket updates."""

    def notify(telemetry: dict[str, Any]) -> None:
        payload = telemetry
        if (
            "connectivity_status" not in telemetry
            and connectivity_service is not None
            and "vehicle_id" in telemetry
        ):
            conn_doc = connectivity_service.get_vehicle_connectivity(
                telemetry["vehicle_id"]
            )
            connectivity = _extract_connectivity(conn_doc or {}, datetime.now(UTC))
            payload = {
                **telemetry,
                "connectivity_status": connectivity["connectivity_status"],
                "is_stale": connectivity["is_stale"],
            }
        message = TelemetryResponse.model_validate(payload).model_dump(mode="json")
        future = asyncio.run_coroutine_threadsafe(
            websocket_manager.broadcast(message["vehicle_id"], message),
            event_loop,
        )
        future.add_done_callback(
            lambda res: _log_broadcast_error(
                res, "WebSocket telemetry broadcast failed"
            )
        )

    return notify


def create_user_notification_callback(
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
) -> Callable[[dict[str, Any]], None]:
    """Create a thread-safe callback for user-scoped notification pushes."""

    def notify(notification: dict[str, Any]) -> None:
        created_at = notification["created_at"]
        timestamp = (
            created_at.isoformat()
            if hasattr(created_at, "isoformat")
            else str(created_at)
        )
        envelope = {
            "event": "notification.created",
            "vehicle_id": notification["vehicle_id"],
            "timestamp": timestamp,
            "data": {
                "notification_id": notification["notification_id"],
                "vehicle_id": notification["vehicle_id"],
                "event_type": notification["event_type"],
                "message": notification["message"],
                "is_read": notification["is_read"],
                "created_at": timestamp,
            },
        }
        future = asyncio.run_coroutine_threadsafe(
            websocket_manager.broadcast_to_user(
                notification["vehicle_id"],
                notification["user_id"],
                envelope,
            ),
            event_loop,
        )
        future.add_done_callback(
            lambda res: _log_broadcast_error(
                res, "WebSocket user notification broadcast failed"
            )
        )

    return notify


def create_connectivity_notification_callback(
    websocket_manager: WebSocketManager,
    event_loop: asyncio.AbstractEventLoop,
) -> Callable[[Any], None]:
    """Create a thread-safe callback for connectivity.changed WebSocket updates."""

    def notify(result: Any) -> None:
        occurred_at = getattr(result, "connectivity_changed_at", None)
        last_comm = getattr(result, "last_communication_at", None)
        timestamp = (
            occurred_at.isoformat()
            if occurred_at is not None and hasattr(occurred_at, "isoformat")
            else None
        )
        last_comm_iso = (
            last_comm.isoformat()
            if last_comm is not None and hasattr(last_comm, "isoformat")
            else None
        )
        raw_status = getattr(result, "connectivity_status", None) or getattr(
            result, "status", None
        )
        status_value = (
            raw_status.value if hasattr(raw_status, "value") else str(raw_status)
        )
        envelope = {
            "event": "connectivity.changed",
            "vehicle_id": result.vehicle_id,
            "timestamp": timestamp or last_comm_iso,
            "data": {
                "status": status_value,
                "lastCommunicationAt": last_comm_iso,
            },
        }
        future = asyncio.run_coroutine_threadsafe(
            websocket_manager.broadcast(result.vehicle_id, envelope),
            event_loop,
        )
        future.add_done_callback(
            lambda res: _log_broadcast_error(
                res, "WebSocket connectivity broadcast failed"
            )
        )

    return notify
