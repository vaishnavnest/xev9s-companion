import pytest
from backend.app.core.exceptions import ReportNotFoundError
from backend.app.services.report_aws import (
    LocalReportQueueClient,
    LocalReportStorageClient,
    ReportQueueClient,
    ReportStorageClient,
    create_report_aws_clients,
)


def test_create_report_clients_local_mode(monkeypatch, tmp_path):
    monkeypatch.setenv("WORKER_MODE", "local")
    monkeypatch.setenv("LOCAL_REPORTS_DIR", str(tmp_path))

    queue_client, storage_client = create_report_aws_clients()

    assert isinstance(queue_client, LocalReportQueueClient)
    assert isinstance(storage_client, LocalReportStorageClient)
    queue_client.enqueue_report({"report_id": "rep-1"})


def test_local_storage_downloads_valid_report(tmp_path):
    report_file = tmp_path / "reports" / "XEV9S000007" / "rep-1.pdf"
    report_file.parent.mkdir(parents=True, exist_ok=True)
    report_file.write_bytes(b"%PDF-1.4\nhello")

    client = LocalReportStorageClient(tmp_path)
    content = client.download_bytes("reports/XEV9S000007/rep-1.pdf")
    assert content == b"%PDF-1.4\nhello"


@pytest.mark.parametrize("bad_key", ["", "../secret.txt", "/etc/passwd", "reports/../../x"])
def test_local_storage_blocks_path_traversal(tmp_path, bad_key):
    client = LocalReportStorageClient(tmp_path)
    with pytest.raises(ValueError, match="Invalid report object key"):
        client.download_bytes(bad_key)


def test_local_storage_raises_not_found_when_missing(tmp_path):
    client = LocalReportStorageClient(tmp_path)
    with pytest.raises(ReportNotFoundError):
        client.download_bytes("reports/XEV9S000007/missing.pdf")


def test_create_report_clients_defaults_to_aws_mode(monkeypatch):
    monkeypatch.delenv("WORKER_MODE", raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")

    queue_client, storage_client = create_report_aws_clients()

    assert isinstance(queue_client, ReportQueueClient)
    assert isinstance(storage_client, ReportStorageClient)
