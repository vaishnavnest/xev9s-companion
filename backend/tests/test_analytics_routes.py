
from datetime import UTC, date, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.routes import analytics as analytics_routes
from backend.app.schemas.analytics import (
    AnalyticsPeriod,
    AnalyticsResponse,
    AnalyticsSummary,
    AnalyticsSummaryData,
    AnalyticsTrend,
    AnalyticsTrendPoint,
    Granularity,
    Meta,
    Period,
)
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


def _sample_response() -> AnalyticsResponse:
    return AnalyticsResponse(
        success=True,
        data=AnalyticsSummaryData(
            period=AnalyticsPeriod(
                type=Period.CUSTOM,
                from_date=date(2026, 11, 20),
                to_date=date(2026, 11, 21),
            ),
            summary=AnalyticsSummary(
                total_distance_km=45.0,
                trip_count=2,
                total_driving_time_seconds=3600,
                average_speed_kmh=45.0,
                total_energy_kwh=8.1,
                efficiency_kwh_per_100_km=18.0,
            ),
            trend=AnalyticsTrend(
                granularity=Granularity.DAY,
                points=[
                    AnalyticsTrendPoint(
                        date="2026-11-20",
                        energy_kwh=3.6,
                        distance_km=20.0,
                        trip_ids=["trp_1"],
                    )
                ],
            ),
        ),
        meta=Meta(
            request_id="req-1",
            timestamp=datetime(2026, 11, 21, 12, 0, tzinfo=UTC),
        ),
        error=None,
    )


def test_get_analytics_summary_success_camel_case_envelope(api):
    client, service, _ = api
    service.get_summary.return_value = _sample_response()

    res = client.get(
        "/vehicles/XEV-001/analytics/summary"
        "?period=CUSTOM&from=2026-11-20&to=2026-11-21"
    )

    assert res.status_code == 200
    service.get_summary.assert_called_once_with(
        user_id="507f1f77bcf86cd799439011",
        vehicle_id="XEV-001",
        period=Period.CUSTOM,
        from_date=date(2026, 11, 20),
        to_date=date(2026, 11, 21),
        request_id=None,
    )

    body = res.json()
    assert body["success"] is True
    assert body["error"] is None
    assert body["meta"]["requestId"] == "req-1"
    assert body["data"]["period"] == {
        "type": "CUSTOM",
        "from": "2026-11-20",
        "to": "2026-11-21",
    }
    assert body["data"]["summary"] == {
        "totalDistanceKm": 45.0,
        "tripCount": 2,
        "totalDrivingTimeSeconds": 3600,
        "averageSpeedKmh": 45.0,
        "totalEnergyKwh": 8.1,
        "efficiencyKwhPer100Km": 18.0,
    }
    assert body["data"]["trend"] == {
        "granularity": "DAY",
        "points": [
            {
                "date": "2026-11-20",
                "energyKwh": 3.6,
                "distanceKm": 20.0,
                "tripIds": ["trp_1"],
            }
        ],
    }


def test_get_analytics_summary_missing_or_invalid_period_422(api):
    client, _, _ = api

    res_missing = client.get("/vehicles/XEV-001/analytics/summary")
    assert res_missing.status_code == 422

    res_invalid = client.get("/vehicles/XEV-001/analytics/summary?period=YEAR")
    assert res_invalid.status_code == 422


def test_get_analytics_summary_invalid_date_422(api):
    client, _, _ = api
    res = client.get(
        "/vehicles/XEV-001/analytics/summary"
        "?period=CUSTOM&from=not-a-date&to=2026-11-21"
    )
    assert res.status_code == 422
