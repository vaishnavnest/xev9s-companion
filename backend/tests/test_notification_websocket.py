import asyncio
from datetime import UTC, datetime
from unittest.mock import AsyncMock, MagicMock

import pytest
from backend.app.communication.websocket_manager import WebSocketManager
from backend.app.communication.websocket_notifications import (
    create_user_notification_callback,
)


@pytest.mark.anyio
async def test_broadcast_to_user_isolates_recipients_on_same_vehicle():
    manager = WebSocketManager()
    ws_user1 = MagicMock()
    ws_user2 = MagicMock()
    for ws in (ws_user1, ws_user2):
        ws.accept = AsyncMock()
        ws.send_json = AsyncMock()
        ws.close = AsyncMock()

    await manager.connect("XEV-001", ws_user1, user_id="user-1")
    await manager.connect("XEV-001", ws_user2, user_id="user-2")

    payload = {"event": "notification.created", "data": {"notification_id": "n1"}}
    await manager.broadcast_to_user("XEV-001", "user-1", payload)

    ws_user1.send_json.assert_awaited_once_with(payload)
    ws_user2.send_json.assert_not_awaited()


@pytest.mark.anyio
async def test_broadcast_to_user_prunes_failed_connection():
    manager = WebSocketManager()
    ws_user1 = MagicMock()
    ws_user1.accept = AsyncMock()
    ws_user1.send_json = AsyncMock(side_effect=RuntimeError("closed"))
    ws_user1.close = AsyncMock()

    await manager.connect("XEV-001", ws_user1, user_id="user-1")
    await manager.broadcast_to_user("XEV-001", "user-1", {"event": "x"})
    await manager.broadcast_to_user("XEV-001", "user-1", {"event": "y"})

    ws_user1.send_json.assert_awaited_once()


@pytest.mark.anyio
async def test_create_user_notification_callback_builds_envelope():
    manager = MagicMock()
    manager.broadcast_to_user = AsyncMock()
    loop = asyncio.get_running_loop()
    notify = create_user_notification_callback(manager, loop)
    created_at = datetime(2026, 11, 30, 12, 0, tzinfo=UTC)

    notify(
        {
            "notification_id": "n-1",
            "user_id": "user-1",
            "vehicle_id": "XEV-001",
            "event_type": "command_failed",
            "message": "Remote lock command failed.",
            "is_read": False,
            "created_at": created_at,
        }
    )
    await asyncio.sleep(0.05)

    manager.broadcast_to_user.assert_awaited_once()
    vehicle_id, user_id, envelope = manager.broadcast_to_user.call_args[0]
    assert vehicle_id == "XEV-001"
    assert user_id == "user-1"
    assert envelope["event"] == "notification.created"
    assert envelope["vehicle_id"] == "XEV-001"
    assert envelope["data"]["notification_id"] == "n-1"
    assert envelope["data"]["event_type"] == "command_failed"
    assert envelope["data"]["is_read"] is False
