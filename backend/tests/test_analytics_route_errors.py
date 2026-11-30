
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.routes import analytics as analytics_routes
from fastapi import FastAPI
from fastapi.testclient import TestClient


@pytest.fixture
def api(monkeypatch):
    service = MagicMock()
    app = FastAPI()
    app.include_router(analytics_routes.router)

    user = {"id": "507f1f77bcf86cd799439011"}
    monkeypatch.setattr(
        analytics_routes, "get_analytics_service", lambda request: service
    )
    app.dependency_overrides[get_current_user] = lambda: user

    with TestClient(app) as client:
        yield client, service, app


def test_get_analytics_summary_error_mapping(api):
    client, service, _ = api

    service.get_summary.side_effect = VehicleAccessDeniedError("Access denied")
    res_403 = client.get("/vehicles/XEV-001/analytics/summary?period=DAY")
    assert res_403.status_code == 403
    assert res_403.json()["detail"] == "Access denied"

    service.get_summary.side_effect = VehicleNotActiveError("Not active")
    res_404 = client.get("/vehicles/XEV-001/analytics/summary?period=DAY")
    assert res_404.status_code == 404
    assert res_404.json()["detail"] == "Not active"

    service.get_summary.side_effect = ValueError("Invalid range")
    res_400 = client.get(
        "/vehicles/XEV-001/analytics/summary"
        "?period=CUSTOM&from=2026-11-20&to=2026-11-21"
    )
    assert res_400.status_code == 400
    assert res_400.json()["detail"] == "Invalid range"


@pytest.mark.parametrize(
    "query",
    [
        "period=CUSTOM&to=2026-11-21",
        "period=CUSTOM&from=2026-11-20",
        "period=CUSTOM&from=2026-11-22&to=2026-11-21",
    ],
)
def test_custom_date_validation_400(api, query):
    client, service, _ = api

    res = client.get(f"/vehicles/XEV-001/analytics/summary?{query}")

    assert res.status_code == 400
    assert "detail" in res.json()
    service.get_summary.assert_not_called()


@pytest.mark.parametrize(
    "query",
    [
        "period=DAY&from=2026-11-20",
        "period=WEEK&to=2026-11-21",
        "period=MONTH&from=2026-11-20&to=2026-11-21",
    ],
)
def test_non_custom_period_rejects_dates_400(api, query):
    client, service, _ = api

    res = client.get(f"/vehicles/XEV-001/analytics/summary?{query}")

    assert res.status_code == 400
    assert "only allowed for CUSTOM" in res.json()["detail"]
    service.get_summary.assert_not_called()


def test_get_analytics_summary_requires_authentication():
    app = FastAPI()
    app.include_router(analytics_routes.router)

    with TestClient(app) as client:
        res = client.get("/vehicles/XEV-001/analytics/summary?period=DAY")

    assert res.status_code == 401


def test_get_analytics_service_fallback():
    request = MagicMock()
    del request.app.state.analytics_service
    request.app.state.database = MagicMock()

    service = analytics_routes.get_analytics_service(request)

    assert service is not None


def test_analytics_route_registered_in_main_openapi():
    from backend.app.main import app

    schema = app.openapi()
    path_item = schema["paths"].get("/vehicles/{vehicleId}/analytics/summary")

    assert path_item is not None
    assert path_item["get"]["operationId"] == "getAnalyticsSummary"
