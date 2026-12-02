from datetime import UTC, date, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import (
    ReportDispatchError,
    ReportNotFoundError,
    ReportNotReadyError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.schemas.report import (
    CreateReportRequest,
    ReportFormat,
    ReportStatus,
    ReportType,
)
from backend.app.services.report_service import ReportService

NOW = datetime(2026, 12, 2, 10, 0, tzinfo=UTC)


@pytest.fixture
def setup():
    report_repo = MagicMock()
    vehicle_repo = MagicMock()
    queue_client = MagicMock()
    storage_client = MagicMock()

    vehicle_repo.get_vehicle_by_id.return_value = {
        "vehicle_id": "XEV-1",
        "is_active": False,  # Inactive owned vehicle must still allow reporting
    }
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    service = ReportService(report_repo, vehicle_repo, queue_client, storage_client)
    return service, report_repo, vehicle_repo, queue_client, storage_client


def _sample_doc(**overrides):
    doc = {
        "report_id": "rep_123",
        "user_id": "user-1",
        "vehicle_id": "XEV-1",
        "report_type": "trip",
        "format": "pdf",
        "from": "2026-12-01",
        "to": "2026-12-02",
        "status": "requested",
        "requested_at": NOW,
        "completed_at": None,
        "failure_reason": None,
        "content_type": "application/pdf",
        "file_name": "rep_123.pdf",
        "file_size_bytes": None,
        "object_key": None,
    }
    doc.update(overrides)
    return doc


@pytest.mark.parametrize(
    ("report_type", "report_format"),
    [
        (ReportType.TRIP, ReportFormat.PDF),
        (ReportType.TRIP, ReportFormat.CSV),
        (ReportType.ENERGY, ReportFormat.PDF),
        (ReportType.ENERGY, ReportFormat.CSV),
    ],
)
def test_create_report_all_combinations(setup, report_type, report_format):
    service, report_repo, _, queue_client, _ = setup
    doc = _sample_doc(
        report_type=report_type.value,
        format=report_format.value,
        file_name=f"rep_123.{report_format.value}",
    )
    report_repo.create_report.return_value = doc

    req = CreateReportRequest(
        vehicle_id=" XEV-1 ",
        report_type=report_type,
        format=report_format,
        from_date=date(2026, 12, 1),
        to_date=date(2026, 12, 2),
    )
    res = service.create_report("user-1", req)

    assert res.status == ReportStatus.REQUESTED
    assert res.download_url is None
    queue_client.enqueue_report.assert_called_once()
    enqueued = queue_client.enqueue_report.call_args[0][0]
    assert enqueued["report_type"] == report_type.value
    assert enqueued["format"] == report_format.value
    assert enqueued["user_id"] == "user-1"


def test_create_report_validation_and_dispatch_failure(setup):
    service, report_repo, vehicle_repo, queue_client, _ = setup

    bad_dates = CreateReportRequest(
        vehicle_id="XEV-1",
        report_type=ReportType.TRIP,
        format=ReportFormat.CSV,
        from_date=date(2026, 12, 5),
        to_date=date(2026, 12, 1),
    )
    with pytest.raises(ValueError, match="'from' date cannot be after"):
        service.create_report("user-1", bad_dates)

    valid_req = CreateReportRequest(
        vehicle_id="XEV-1",
        report_type=ReportType.TRIP,
        format=ReportFormat.CSV,
        from_date=date(2026, 12, 1),
        to_date=date(2026, 12, 2),
    )
    vehicle_repo.is_vehicle_associated_with_user.return_value = False
    with pytest.raises(VehicleAccessDeniedError):
        service.create_report("user-1", valid_req)

    vehicle_repo.get_vehicle_by_id.return_value = None
    with pytest.raises(VehicleNotActiveError):
        service.create_report("user-1", valid_req)

    vehicle_repo.get_vehicle_by_id.return_value = {"vehicle_id": "XEV-1"}
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    report_repo.create_report.return_value = _sample_doc()
    queue_client.enqueue_report.side_effect = RuntimeError("SQS unavailable")

    with pytest.raises(ReportDispatchError):
        service.create_report("user-1", valid_req)
    report_repo.mark_dispatch_failed.assert_called_once()


def test_get_list_and_download_report(setup):
    service, report_repo, vehicle_repo, _, storage_client = setup

    report_repo.get_report_by_id.return_value = None
    with pytest.raises(ReportNotFoundError):
        service.get_report("user-1", "rep-missing")

    report_repo.get_report_by_id.return_value = _sample_doc(user_id="other-user")
    with pytest.raises(VehicleAccessDeniedError):
        service.get_report("user-1", "rep_123")

    report_repo.get_report_by_id.return_value = _sample_doc(status="processing")
    with pytest.raises(ReportNotReadyError):
        service.download_report("user-1", "rep_123")

    completed_doc = _sample_doc(
        status="completed",
        completed_at=NOW,
        object_key="reports/XEV-1/rep_123.pdf",
        file_size_bytes=128,
    )
    report_repo.get_report_by_id.return_value = completed_doc
    storage_client.download_bytes.return_value = b"%PDF-1.4"

    meta = service.get_report("user-1", "rep_123")
    assert meta.download_url == "/reports/rep_123/download"

    data, mime, fname = service.download_report("user-1", "rep_123")
    assert data == b"%PDF-1.4"
    assert mime == "application/pdf"
    assert fname == "rep_123.pdf"

    vehicle_repo.is_vehicle_associated_with_user.return_value = False
    with pytest.raises(VehicleAccessDeniedError):
        service.list_reports("user-1", vehicle_id="XEV-OTHER")
