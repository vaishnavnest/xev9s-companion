import logging
from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import VehicleNotActiveError
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.telemetry_service import TelemetryService
from pymongo.errors import PyMongoError


def _make_payload() -> TelemetryPayload:
    return TelemetryPayload(
        vehicle_id=" XEV9S-001 ",
        timestamp=datetime(2026, 11, 30, 9, 0, tzinfo=UTC),
        battery_percentage=80.0,
        estimated_range_km=300.0,
        speed_kph=0.0,
        odometer_km=1200.5,
        latitude=8.5241,
        longitude=76.9366,
        operating_state="parked",
        is_locked=True,
        charging_status="disconnected",
        charging_power_kw=0.0,
        cabin_preconditioning_active=False,
    )


def _make_deps():
    telemetry_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {
        "vehicle_id": "XEV9S-001",
        "is_active": True,
    }
    return telemetry_repo, vehicle_repo, MagicMock()


def test_connectivity_called_with_normalized_id_and_received_at():
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    received_at = payload.timestamp + timedelta(minutes=5)
    saved = {"vehicle_id": "XEV9S-001", "received_at": received_at}
    telemetry_repo.save_telemetry.return_value = saved

    service = TelemetryService(
        telemetry_repo, vehicle_repo, connectivity_service=connectivity_service
    )
    result = service.ingest_telemetry(payload)

    assert result == saved
    connectivity_service.process_communication.assert_called_once_with(
        "XEV9S-001", received_at
    )
    assert (
        connectivity_service.process_communication.call_args.args[1]
        != payload.timestamp
    )


def test_paused_charging_telemetry_counts_as_communication():
    payload = _make_payload().model_copy(
        update={
            "operating_state": "charging",
            "charging_status": "paused",
            "charging_power_kw": 0.0,
        }
    )
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    received_at = payload.timestamp + timedelta(minutes=5)
    telemetry_repo.save_telemetry.return_value = {
        "vehicle_id": "XEV9S-001",
        "received_at": received_at,
    }

    service = TelemetryService(
        telemetry_repo,
        vehicle_repo,
        connectivity_service=connectivity_service,
    )
    service.ingest_telemetry(payload)

    connectivity_service.process_communication.assert_called_once_with(
        "XEV9S-001", received_at
    )


def test_connectivity_not_called_when_vehicle_inactive():
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    vehicle_repo.get_active_vehicle_by_id.return_value = None
    service = TelemetryService(
        telemetry_repo, vehicle_repo, connectivity_service=connectivity_service
    )

    with pytest.raises(VehicleNotActiveError):
        service.ingest_telemetry(payload)

    connectivity_service.process_communication.assert_not_called()


def test_connectivity_not_called_when_persistence_fails():
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    telemetry_repo.save_telemetry.side_effect = PyMongoError("insert failed")
    service = TelemetryService(
        telemetry_repo, vehicle_repo, connectivity_service=connectivity_service
    )

    with pytest.raises(PyMongoError):
        service.ingest_telemetry(payload)

    connectivity_service.process_communication.assert_not_called()


def test_connectivity_error_is_logged_and_propagated(caplog):
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    trip_service, on_ingested = MagicMock(), MagicMock()
    telemetry_repo.save_telemetry.return_value = {
        "vehicle_id": "XEV9S-001",
        "received_at": datetime.now(UTC),
    }
    connectivity_service.process_communication.side_effect = PyMongoError("db down")
    service = TelemetryService(
        telemetry_repo,
        vehicle_repo,
        trip_service=trip_service,
        on_telemetry_ingested=on_ingested,
        connectivity_service=connectivity_service,
    )

    with caplog.at_level(logging.ERROR), pytest.raises(PyMongoError):
        service.ingest_telemetry(payload)

    assert "Connectivity processing failed for vehicle XEV9S-001" in caplog.text
    trip_service.process_telemetry.assert_not_called()
    on_ingested.assert_not_called()


def test_compatible_when_connectivity_service_not_injected():
    payload = _make_payload()
    telemetry_repo, vehicle_repo, _ = _make_deps()
    saved = {"vehicle_id": "XEV9S-001"}
    telemetry_repo.save_telemetry.return_value = saved
    service = TelemetryService(telemetry_repo, vehicle_repo)

    assert service.ingest_telemetry(payload) == saved


@pytest.mark.parametrize(
    "saved_doc",
    [
        {"vehicle_id": "XEV9S-001"},
        {"vehicle_id": "XEV9S-001", "received_at": None},
        {"vehicle_id": "XEV9S-001", "received_at": "2026-11-30T10:00:00Z"},
    ],
)
def test_invalid_or_missing_received_at_is_rejected(saved_doc):
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    telemetry_repo.save_telemetry.return_value = saved_doc
    service = TelemetryService(
        telemetry_repo, vehicle_repo, connectivity_service=connectivity_service
    )

    with pytest.raises(ValueError, match="received_at"):
        service.ingest_telemetry(payload)

    connectivity_service.process_communication.assert_not_called()


def test_trip_and_notification_hooks_run_after_connectivity():
    payload = _make_payload()
    telemetry_repo, vehicle_repo, connectivity_service = _make_deps()
    call_order = []
    trip_service = MagicMock()
    connectivity_service.process_communication.side_effect = (
        lambda *_args: call_order.append("connectivity")
    )
    trip_service.process_telemetry.side_effect = (
        lambda *_args: call_order.append("trip")
    )
    telemetry_repo.save_telemetry.return_value = {
        "vehicle_id": "XEV9S-001",
        "received_at": datetime.now(UTC),
    }

    service = TelemetryService(
        telemetry_repo,
        vehicle_repo,
        trip_service=trip_service,
        on_telemetry_ingested=lambda *_args: call_order.append("notification"),
        connectivity_service=connectivity_service,
    )
    service.ingest_telemetry(payload)

    assert call_order == ["connectivity", "trip", "notification"]
