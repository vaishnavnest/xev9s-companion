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
        sort="-created_at",
        category=None,
        from_time=None,
        to_time=None,
    )


def test_list_notifications_forwards_sort_category_and_time_filters():
    mock_service = MagicMock()
    mock_service.list_notifications.return_value = NotificationListResponse(
        notifications=[],
        pagination=Pagination(page=1, page_size=20, total_items=0, total_pages=0),
    )
    client = _make_client(mock_service=mock_service)

    response = client.get(
        "/notifications?sort=-occurredAt&category=CHARGING&from=2026-12-01T00:00:00Z&to=2026-12-03T00:00:00Z"
    )
    assert response.status_code == 200
    mock_service.list_notifications.assert_called_once_with(
        user_id="user-1",
        page=1,
        page_size=20,
        vehicle_id=None,
        is_read=None,
        sort="-occurredAt",
        category="CHARGING",
        from_time=datetime(2026, 12, 1, 0, 0, tzinfo=UTC),
        to_time=datetime(2026, 12, 3, 0, 0, tzinfo=UTC),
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


def test_unread_count_and_mark_all_read():
    mock_service = MagicMock()
    mock_service.get_unread_count.return_value = 4
    mock_service.mark_all_read.return_value = 3
    client = _make_client(mock_service=mock_service)

    res = client.get("/notifications/unread-count?vehicle_id=XEV-001")
    assert res.status_code == 200
    assert res.json() == {"unread_count": 4}
    mock_service.get_unread_count.assert_called_once_with(
        user_id="user-1", vehicle_id="XEV-001"
    )

    read_all = client.post("/notifications/read-all", json={"vehicleId": "XEV-001"})
    assert read_all.status_code == 200
    assert read_all.json() == {"updated_count": 3}
    mock_service.mark_all_read.assert_called_once_with(
        user_id="user-1", vehicle_id="XEV-001"
    )


def test_get_patch_and_delete_notification():
    mock_service = MagicMock()
    mock_service.get_notification.return_value = _sample_response(is_read=False)
    mock_service.set_notification_read.return_value = _sample_response(is_read=False)
    mock_service.delete_notifications.return_value = 2
    client = _make_client(mock_service=mock_service)

    get_res = client.get("/notifications/notif-1")
    assert get_res.status_code == 200
    assert get_res.json()["notification_id"] == "notif-1"

    patch_res = client.patch("/notifications/notif-1", json={"read": False})
    assert patch_res.status_code == 200
    assert patch_res.json()["is_read"] is False
    mock_service.set_notification_read.assert_called_once_with(
        user_id="user-1", notification_id="notif-1", is_read=False
    )

    del_res = client.delete("/notifications/notif-1")
    assert del_res.status_code == 200
    mock_service.delete_notification.assert_called_once_with(
        user_id="user-1", notification_id="notif-1"
    )

    bulk_res = client.post(
        "/notifications/delete", json={"notificationIds": ["n1", "n2"]}
    )
    assert bulk_res.status_code == 200
    assert bulk_res.json() == {"deleted_count": 2}
    mock_service.delete_notifications.assert_called_once_with(
        user_id="user-1", notification_ids=["n1", "n2"]
    )
