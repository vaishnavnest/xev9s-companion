from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    HistoryRecordNotFoundError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.main import app as main_app
from backend.app.routes import history as history_routes
from backend.app.schemas.history import (
    HistoryCategory,
    HistoryDetailResponse,
    HistoryListResponse,
)
from backend.app.schemas.trip import Pagination
from backend.app.services.notification_service import NotificationService
from fastapi import FastAPI
from fastapi.testclient import TestClient

NOW = datetime(2026, 12, 1, 12, 0, tzinfo=UTC)


@pytest.fixture
def api(monkeypatch):
    service = MagicMock()
    app = FastAPI()
    app.include_router(history_routes.router)
    monkeypatch.setattr(history_routes, "get_history_service", lambda req: service)
    app.dependency_overrides[get_current_user] = lambda: {"id": "user-1"}
    with TestClient(app) as client:
        yield client, service, app


def test_history_routes_registered_in_main_app():
    paths = set(main_app.openapi()["paths"].keys())
    assert "/vehicles/{vehicle_id}/history" in paths
    assert "/vehicles/{vehicle_id}/history/{record_id}" in paths


@pytest.mark.parametrize("category", [c.value for c in HistoryCategory])
def test_list_history_route_all_categories(api, category):
    client, service, _ = api
    service.list_history.return_value = HistoryListResponse(
        category=HistoryCategory(category),
        vehicle_id="XEV-1",
        records=[],
        pagination=Pagination(page=1, page_size=20, total_items=0, total_pages=0),
    )
    res = client.get(f"/vehicles/XEV-1/history?category={category}")
    assert res.status_code == 200
    body = res.json()
    assert body["category"] == category
    assert body["vehicle_id"] == "XEV-1"
    assert body["records"] == []
    assert body["pagination"]["total_items"] == 0


def test_get_history_detail_route_success(api):
    client, service, _ = api
    service.get_history_detail.return_value = HistoryDetailResponse(
        category=HistoryCategory.VEHICLE_EVENTS,
        vehicle_id="XEV-1",
        record={
            "event_id": "ev-1",
            "vehicle_id": "XEV-1",
            "event_type": "charging_started",
            "timestamp": NOW,
        },
    )
    res = client.get("/vehicles/XEV-1/history/ev-1?category=vehicle_events")
    assert res.status_code == 200
    assert res.json()["record"]["event_id"] == "ev-1"


def test_history_routes_auth_and_error_codes(api):
    client, service, app = api

    res = client.get("/vehicles/XEV-1/history?category=invalid")
    assert res.status_code == 422

    res = client.get("/vehicles/XEV-1/history?category=telemetry&page_size=101")
    assert res.status_code == 422

    service.list_history.side_effect = ValueError("Invalid sort")
    assert client.get("/vehicles/XEV-1/history?category=telemetry").status_code == 400

    service.list_history.side_effect = VehicleAccessDeniedError("Denied")
    assert client.get("/vehicles/XEV-1/history?category=telemetry").status_code == 403

    service.list_history.side_effect = VehicleNotActiveError("Missing")
    assert client.get("/vehicles/XEV-1/history?category=telemetry").status_code == 404

    service.get_history_detail.side_effect = HistoryRecordNotFoundError("Not found")
    assert (
        client.get("/vehicles/XEV-1/history/rec-1?category=commands").status_code == 404
    )

    app.dependency_overrides.pop(get_current_user)
    assert client.get("/vehicles/XEV-1/history?category=telemetry").status_code == 401


def test_notification_service_list_checks_vehicle_ownership():
    notif_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.is_vehicle_associated_with_user.return_value = False
    service = NotificationService(notif_repo, vehicle_repo)

    with pytest.raises(VehicleAccessDeniedError):
        service.list_notifications(user_id="user-1", vehicle_id="XEV-OTHER")
    notif_repo.list_notifications.assert_not_called()
