from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest

from backend.app.core.exceptions import VehicleOfflineError
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.repositories.vehicle_repository_helpers import (
    build_user_vehicle_summaries,
)
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.schemas.vehicle import VehicleResponse
from backend.app.services.command_validation import ensure_vehicle_online
from backend.app.services.connectivity_runtime import create_connectivity_callbacks
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityTransition,
)
from backend.app.services.location_service import LocationService
from backend.app.services.telemetry_service import TelemetryService


def test_connectivity_callbacks_notify_only_genuine_transitions():
    notif_service = MagicMock()
    notif_service.notify_connectivity_lost.side_effect = RuntimeError("ws down")
    on_lost, on_restored = create_connectivity_callbacks(notif_service)
    now = datetime.now(UTC)

    on_lost(
        ConnectivityResult(
            "XEV9S-001", ConnectivityStatus.OFFLINE, ConnectivityTransition.BECAME_OFFLINE, now, now
        )
    )
    notif_service.notify_connectivity_lost.assert_called_once_with(
        vehicle_id="XEV9S-001", occurred_at=now
    )

    on_restored(
        ConnectivityResult(
            "XEV9S-001", ConnectivityStatus.ONLINE, ConnectivityTransition.INITIAL_ONLINE, now, now
        )
    )
    notif_service.notify_connectivity_restored.assert_not_called()

    on_restored(
        ConnectivityResult(
            "XEV9S-001", ConnectivityStatus.ONLINE, ConnectivityTransition.RESTORED_ONLINE, now, now
        )
    )
    notif_service.notify_connectivity_restored.assert_called_once_with(
        vehicle_id="XEV9S-001", occurred_at=now
    )


def test_telemetry_service_triggers_restored_hook_only_on_restoration():
    telemetry_repo, vehicle_repo, conn_service = MagicMock(), MagicMock(), MagicMock()
    on_restored = MagicMock()
    now = datetime.now(UTC)
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S-001"}
    telemetry_repo.save_telemetry.return_value = {"vehicle_id": "XEV9S-001", "received_at": now}
    payload = TelemetryPayload(
        vehicle_id="XEV9S-001", timestamp=now, battery_percentage=80.0,
        estimated_range_km=300.0, speed_kph=0.0, odometer_km=1200.0,
        latitude=8.52, longitude=76.93, operating_state="parked",
        is_locked=True, charging_status="disconnected", charging_power_kw=0.0,
        cabin_preconditioning_active=False,
    )
    service = TelemetryService(
        telemetry_repo, vehicle_repo,
        connectivity_service=conn_service, on_connectivity_restored=on_restored,
    )

    conn_service.process_communication.return_value = ConnectivityResult(
        "XEV9S-001", ConnectivityStatus.ONLINE, ConnectivityTransition.INITIAL_ONLINE, now, now
    )
    service.ingest_telemetry(payload)
    on_restored.assert_not_called()

    conn_service.process_communication.return_value = ConnectivityResult(
        "XEV9S-001", ConnectivityStatus.ONLINE, ConnectivityTransition.RESTORED_ONLINE, now, now
    )
    service.ingest_telemetry(payload)
    on_restored.assert_called_once()


def test_vehicle_summary_exposes_stale_offline_and_fresh_online_state():
    now = datetime.now(UTC)
    assoc = [{"vehicle_id": "XEV9S-001", "association_status": "active", "associated_at": now}]
    offline_vehicles = {
        "XEV9S-001": {
            "model": "XEV 9S", "connectivity_status": "offline",
            "last_communication_at": now - timedelta(seconds=60),
        }
    }
    offline_summary = VehicleResponse.model_validate(
        build_user_vehicle_summaries(assoc, offline_vehicles)[0]
    )
    assert offline_summary.connectivity_status == "offline"
    assert offline_summary.is_stale is True
    assert offline_summary.seconds_since_last_communication >= 60

    online_vehicles = {
        "XEV9S-001": {
            "model": "XEV 9S", "connectivity_status": "online",
            "last_communication_at": now - timedelta(seconds=5),
        }
    }
    online_summary = VehicleResponse.model_validate(
        build_user_vehicle_summaries(assoc, online_vehicles)[0]
    )
    assert online_summary.connectivity_status == "online"
    assert online_summary.is_stale is False


def test_location_service_preserves_last_location_while_offline_and_updates_online():
    vehicle_repo, telemetry_repo, conn_service = MagicMock(), MagicMock(), MagicMock()
    now = datetime.now(UTC)
    vehicle_repo.get_vehicle_by_id.return_value = {"vehicle_id": "XEV9S-001", "is_active": True}
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    telemetry_repo.get_latest_telemetry.return_value = {"operating_state": "parked"}
    telemetry_repo.get_latest_valid_location.return_value = {
        "latitude": 8.5241, "longitude": 76.9366, "timestamp": now - timedelta(minutes=2),
    }
    service = LocationService(
        vehicle_repo, telemetry_repo, connectivity_service=conn_service
    )

    conn_service.get_vehicle_connectivity.return_value = {
        "connectivity_status": "offline",
        "last_communication_at": now - timedelta(minutes=2),
    }
    offline_loc = service.get_vehicle_location("user-1", "XEV9S-001")
    assert offline_loc.connectivity_status == "offline"
    assert offline_loc.is_current is False
    assert offline_loc.latitude == 8.5241

    telemetry_repo.get_latest_valid_location.return_value = {
        "latitude": 8.5241, "longitude": 76.9366, "timestamp": now - timedelta(seconds=2),
    }
    conn_service.get_vehicle_connectivity.return_value = {
        "connectivity_status": "online",
        "last_communication_at": now - timedelta(seconds=2),
    }
    online_loc = service.get_vehicle_location("user-1", "XEV9S-001")
    assert online_loc.connectivity_status == "online"
    assert online_loc.is_current is True


def test_command_validation_uses_connectivity_service():
    telemetry_repo, conn_service = MagicMock(), MagicMock()
    now = datetime.now(UTC)

    conn_service.get_vehicle_connectivity.return_value = {
        "connectivity_status": "offline", "last_communication_at": now - timedelta(minutes=1),
    }
    with pytest.raises(VehicleOfflineError):
        ensure_vehicle_online(telemetry_repo, "XEV9S-001", connectivity_service=conn_service)

    conn_service.get_vehicle_connectivity.return_value = {
        "connectivity_status": "online", "last_communication_at": now - timedelta(seconds=5),
    }
    ensure_vehicle_online(telemetry_repo, "XEV9S-001", connectivity_service=conn_service)
