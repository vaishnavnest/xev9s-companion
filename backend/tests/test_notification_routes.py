from datetime import UTC, datetime
from unittest.mock import MagicMock

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import NotificationNotFoundError
from backend.app.main import app as main_app
from backend.app.routes.notifications import router as notifications_router
from backend.app.schemas.notification import (
    NotificationEventType,
    NotificationListResponse,
    NotificationResponse,
)
from backend.app.schemas.trip import Pagination
from fastapi import FastAPI
from fastapi.testclient import TestClient


def _make_client(mock_service: MagicMock | None = None, authenticated: bool = True):
    test_app = FastAPI()
    test_app.include_router(notifications_router)
    if mock_service is not None:
        test_app.state.notification_service = mock_service
    if authenticated:
        test_app.dependency_overrides[get_current_user] = lambda: {"id": "user-1"}
    return TestClient(test_app)


def _sample_response(is_read: bool = False) -> NotificationResponse:
    return NotificationResponse(
        notification_id="notif-1",
        vehicle_id="XEV-001",
        event_type=NotificationEventType.TRIP_COMPLETED,
        message="Trip completed.",
        metadata={"trip_id": "trp-1"},
        is_read=is_read,
        read_at=datetime.now(UTC) if is_read else None,
        created_at=datetime.now(UTC),
    )


def test_notifications_router_registered_in_main_app():
    paths = set(main_app.openapi()["paths"].keys())
    assert "/notifications" in paths
    assert "/notifications/{notification_id}/read" in paths


def test_list_notifications_requires_auth():
    client = _make_client(authenticated=False)
    response = client.get("/notifications")
    assert response.status_code == 401


def test_list_notifications_returns_user_scoped_results():
    mock_service = MagicMock()
    mock_service.list_notifications.return_value = NotificationListResponse(
        notifications=[_sample_response()],
        pagination=Pagination(page=1, page_size=20, total_items=1, total_pages=1),
    )
    client = _make_client(mock_service=mock_service)

    response = client.get("/notifications?vehicle_id=XEV-001&is_read=false")
    assert response.status_code == 200
    body = response.json()
    assert len(body["notifications"]) == 1
    assert body["notifications"][0]["notification_id"] == "notif-1"
    mock_service.list_notifications.assert_called_once_with(
        user_id="user-1",
        page=1,
        page_size=20,
        vehicle_id="XEV-001",
        is_read=False,
    )


def test_mark_notification_read_success():
    mock_service = MagicMock()
    mock_service.mark_notification_read.return_value = _sample_response(is_read=True)
    client = _make_client(mock_service=mock_service)

    response = client.patch("/notifications/notif-1/read")
    assert response.status_code == 200
    assert response.json()["is_read"] is True
    mock_service.mark_notification_read.assert_called_once_with(
        user_id="user-1",
        notification_id="notif-1",
    )


def test_mark_notification_read_not_found_returns_404():
    mock_service = MagicMock()
    mock_service.mark_notification_read.side_effect = NotificationNotFoundError(
        "Notification notif-other not found"
    )
    client = _make_client(mock_service=mock_service)

    response = client.patch("/notifications/notif-other/read")
    assert response.status_code == 404
