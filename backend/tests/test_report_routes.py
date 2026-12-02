from datetime import UTC, date, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    ReportDispatchError,
    ReportNotFoundError,
    ReportNotReadyError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.main import app as main_app
from backend.app.routes import reports as report_routes
from backend.app.schemas.report import (
    Report,
    ReportFormat,
    ReportListResponse,
    ReportStatus,
    ReportType,
)
from backend.app.schemas.trip import Pagination
from fastapi import FastAPI
from fastapi.testclient import TestClient

NOW = datetime(2026, 12, 2, 10, 0, tzinfo=UTC)


@pytest.fixture
def api(monkeypatch):
    service = MagicMock()
    app = FastAPI()
    app.include_router(report_routes.router)
    monkeypatch.setattr(report_routes, "get_report_service", lambda req: service)
    app.dependency_overrides[get_current_user] = lambda: {"id": "user-1"}
    with TestClient(app) as client:
        yield client, service, app


def _sample_report(status=ReportStatus.REQUESTED, fmt=ReportFormat.PDF):
    return Report(
        report_id="rep_123",
        vehicle_id="XEV-1",
        report_type=ReportType.TRIP,
        format=fmt,
        from_date=date(2026, 12, 1),
        to_date=date(2026, 12, 2),
        status=status,
        requested_at=NOW,
        download_url="/reports/rep_123/download" if status == ReportStatus.COMPLETED else None,
    )


def test_report_routes_registered_in_main_app():
    paths = set(main_app.openapi()["paths"].keys())
    assert "/reports" in paths
    assert "/reports/{report_id}" in paths
    assert "/reports/{report_id}/download" in paths


def test_create_report_route_202_and_errors(api):
    client, service, app = api
    service.create_report.return_value = _sample_report()

    payload = {
        "vehicle_id": "XEV-1",
        "report_type": "trip",
        "format": "pdf",
        "from": "2026-12-01",
        "to": "2026-12-02",
    }
    res = client.post("/reports", json=payload)
    assert res.status_code == 202
    assert res.json()["report_id"] == "rep_123"
    assert res.json()["status"] == "requested"

    assert client.post("/reports", json={**payload, "report_type": "bad"}).status_code == 422

    service.create_report.side_effect = ValueError("Bad range")
    assert client.post("/reports", json=payload).status_code == 400

    service.create_report.side_effect = VehicleAccessDeniedError("Denied")
    assert client.post("/reports", json=payload).status_code == 403

    service.create_report.side_effect = VehicleNotActiveError("Missing")
    assert client.post("/reports", json=payload).status_code == 404

    service.create_report.side_effect = ReportDispatchError("Queue down")
    assert client.post("/reports", json=payload).status_code == 503

    app.dependency_overrides.pop(get_current_user)
    assert client.post("/reports", json=payload).status_code == 401


def test_list_and_get_report_routes(api):
    client, service, _ = api
    service.list_reports.return_value = ReportListResponse(
        reports=[_sample_report(ReportStatus.COMPLETED)],
        pagination=Pagination(page=1, page_size=20, total_items=1, total_pages=1),
    )
    res = client.get("/reports?vehicle_id=XEV-1&status=completed")
    assert res.status_code == 200
    assert len(res.json()["reports"]) == 1

    service.get_report.return_value = _sample_report(ReportStatus.COMPLETED)
    assert client.get("/reports/rep_123").status_code == 200

    service.get_report.side_effect = ReportNotFoundError("Missing")
    assert client.get("/reports/rep_missing").status_code == 404


@pytest.mark.parametrize(
    ("content", "mime", "filename"),
    [
        (b"%PDF-1.4", "application/pdf", "rep_123.pdf"),
        (b"col1,col2\n1,2\n", "text/csv", "rep_123.csv"),
    ],
)
def test_download_report_route_success_and_409(api, content, mime, filename):
    client, service, _ = api
    service.download_report.return_value = (content, mime, filename)

    res = client.get("/reports/rep_123/download")
    assert res.status_code == 200
    assert res.content == content
    assert res.headers["content-type"].startswith(mime)
    assert f'filename="{filename}"' in res.headers["content-disposition"]

    service.download_report.side_effect = ReportNotReadyError("REPORT_NOT_READY")
    assert client.get("/reports/rep_123/download").status_code == 409
