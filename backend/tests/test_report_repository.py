from datetime import UTC, date, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.repositories.report_repository import ReportRepository
from backend.app.schemas.report import ReportFormat, ReportStatus, ReportType
from pymongo import ASCENDING, DESCENDING


def test_create_and_get_report():
    collection = MagicMock()
    repo = ReportRepository(collection)

    doc = repo.create_report(
        user_id="user-1",
        vehicle_id="XEV-1",
        report_type=ReportType.TRIP,
        report_format=ReportFormat.PDF,
        from_date=date(2026, 12, 1),
        to_date=date(2026, 12, 2),
    )

    collection.insert_one.assert_called_once_with(doc)
    assert doc["status"] == "requested"
    assert doc["report_id"].startswith("rep_")
    assert doc["content_type"] == "application/pdf"
    assert doc["from"] == "2026-12-01"

    now = datetime(2026, 12, 2, 10, 0, tzinfo=UTC)
    collection.find_one.return_value = {**doc, "requested_at": now}
    found = repo.get_report_by_id(doc["report_id"])
    assert found is not None
    assert found["requested_at"].tzinfo == UTC
    collection.find_one.assert_called_once_with(
        {"report_id": doc["report_id"]}, {"_id": 0}
    )


def test_mark_dispatch_failed():
    collection = MagicMock()
    now = datetime(2026, 12, 2, 10, 0, tzinfo=UTC)
    collection.find_one_and_update.return_value = {
        "report_id": "rep-1",
        "status": "failed",
        "failure_reason": "Queue down",
        "requested_at": now,
    }
    repo = ReportRepository(collection)

    updated = repo.mark_dispatch_failed("rep-1", "Queue down")
    assert updated is not None
    assert updated["status"] == "failed"
    query = collection.find_one_and_update.call_args[0][0]
    assert query == {"report_id": "rep-1", "status": "requested"}


def test_list_reports_filters_pagination_and_sort():
    collection = MagicMock()
    cursor = MagicMock()
    now = datetime(2026, 12, 2, 10, 0, tzinfo=UTC)
    cursor.sort.return_value = cursor
    cursor.skip.return_value = cursor
    cursor.limit.return_value = [{"report_id": "rep-1", "requested_at": now}]
    collection.find.return_value = cursor
    collection.count_documents.return_value = 1
    repo = ReportRepository(collection)

    items, total = repo.list_reports(
        user_id="user-1",
        page=2,
        page_size=10,
        sort="+completed_at",
        vehicle_id="XEV-1",
        status=ReportStatus.COMPLETED,
    )

    assert total == 1
    assert len(items) == 1
    collection.find.assert_called_once_with(
        {"user_id": "user-1", "vehicle_id": "XEV-1", "status": "completed"},
        {"_id": 0},
    )
    cursor.sort.assert_called_once_with([("completed_at", ASCENDING)])
    cursor.skip.assert_called_once_with(10)
    cursor.limit.assert_called_once_with(10)


def test_list_reports_default_sort_and_invalid_sort():
    collection = MagicMock()
    cursor = MagicMock()
    cursor.sort.return_value = cursor
    cursor.skip.return_value = cursor
    cursor.limit.return_value = []
    collection.find.return_value = cursor
    collection.count_documents.return_value = 0
    repo = ReportRepository(collection)

    repo.list_reports(user_id="user-1")
    cursor.sort.assert_called_once_with([("requested_at", DESCENDING)])

    with pytest.raises(ValueError, match="Unsupported sort field"):
        repo.list_reports(user_id="user-1", sort="-invalid")
