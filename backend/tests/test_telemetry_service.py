
from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.telemetry_service import TelemetryService


@pytest.fixture
def repositories():
    return MagicMock(), MagicMock()


@pytest.fixture
def telemetry_service(repositories):
    telemetry_repository, vehicle_repository = repositories
    return TelemetryService(telemetry_repository, vehicle_repository)


@pytest.fixture
def valid_telemetry():
    return TelemetryPayload(
        vehicle_id=" XEV9S-001 ",
        timestamp=datetime.now(UTC),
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


def test_ingest_telemetry_success(
    telemetry_service,
    repositories,
    valid_telemetry,
):
    telemetry_repository, vehicle_repository = repositories
    expected = {"vehicle_id": "XEV9S-001"}
    vehicle_repository.get_active_vehicle_by_id.return_value = {
        "vehicle_id": "XEV9S-001",
        "is_active": True,
    }
    telemetry_repository.save_telemetry.return_value = expected

    result = telemetry_service.ingest_telemetry(valid_telemetry)

    assert result == expected
    vehicle_repository.get_active_vehicle_by_id.assert_called_once_with(
        "XEV9S-001"
    )
    saved_payload = telemetry_repository.save_telemetry.call_args.args[0]
    assert saved_payload.vehicle_id == "XEV9S-001"


def test_ingest_telemetry_inactive_vehicle(
    telemetry_service,
    repositories,
    valid_telemetry,
):
    telemetry_repository, vehicle_repository = repositories
    vehicle_repository.get_active_vehicle_by_id.return_value = None

    with pytest.raises(VehicleNotActiveError):
        telemetry_service.ingest_telemetry(valid_telemetry)

    telemetry_repository.save_telemetry.assert_not_called()


def test_get_latest_telemetry_success(
    telemetry_service,
    repositories,
):
    telemetry_repository, vehicle_repository = repositories
    expected = {"vehicle_id": "XEV9S-001"}
    vehicle_repository.is_vehicle_associated_with_user.return_value = True
    telemetry_repository.get_latest_telemetry.return_value = expected

    result = telemetry_service.get_latest_telemetry(
        "user-123",
        " XEV9S-001 ",
    )

    assert result == expected
    vehicle_repository.is_vehicle_associated_with_user.assert_called_once_with(
        "user-123",
        "XEV9S-001",
    )
    telemetry_repository.get_latest_telemetry.assert_called_once_with(
        "XEV9S-001"
    )


def test_get_latest_telemetry_access_denied(
    telemetry_service,
    repositories,
):
    telemetry_repository, vehicle_repository = repositories
    vehicle_repository.is_vehicle_associated_with_user.return_value = False

    with pytest.raises(VehicleAccessDeniedError):
        telemetry_service.get_latest_telemetry(
            "user-123",
            "XEV9S-001",
        )

    telemetry_repository.get_latest_telemetry.assert_not_called()


def test_get_telemetry_history_success(
    telemetry_service,
    repositories,
):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time + timedelta(hours=1)
    expected = [{"vehicle_id": "XEV9S-001"}]
    vehicle_repository.is_vehicle_associated_with_user.return_value = True
    telemetry_repository.get_telemetry_history.return_value = expected

    result = telemetry_service.get_telemetry_history(
        "user-123",
        "XEV9S-001",
        start_time,
        end_time,
        limit=50,
    )

    assert result == expected
    telemetry_repository.get_telemetry_history.assert_called_once_with(
        "XEV9S-001",
        start_time,
        end_time,
        50,
    )


def test_get_telemetry_history_invalid_time_range(
    telemetry_service,
    repositories,
):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time - timedelta(hours=1)

    with pytest.raises(ValueError, match="Start time must be before end time"):
        telemetry_service.get_telemetry_history(
            "user-123",
            "XEV9S-001",
            start_time,
            end_time,
        )

    vehicle_repository.is_vehicle_associated_with_user.assert_not_called()
    telemetry_repository.get_telemetry_history.assert_not_called()


@pytest.mark.parametrize("limit", [0, 1001])
def test_get_telemetry_history_invalid_limit(
    telemetry_service,
    repositories,
    limit,
):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time + timedelta(hours=1)

    with pytest.raises(ValueError, match="Limit must be between 1 and 1000"):
        telemetry_service.get_telemetry_history(
            "user-123",
            "XEV9S-001",
            start_time,
            end_time,
            limit,
        )

    vehicle_repository.is_vehicle_associated_with_user.assert_not_called()
    telemetry_repository.get_telemetry_history.assert_not_called()


def test_get_latest_telemetry_attaches_connectivity_from_service(
    repositories,
):
    telemetry_repository, vehicle_repository = repositories
    connectivity_service = MagicMock()
    service = TelemetryService(
        telemetry_repository,
        vehicle_repository,
        connectivity_service=connectivity_service,
    )
    vehicle_repository.is_vehicle_associated_with_user.return_value = True
    telemetry_repository.get_latest_telemetry.return_value = {
        "vehicle_id": "XEV9S-001",
    }
    connectivity_service.get_vehicle_connectivity.return_value = {
        "connectivity_status": "online",
        "last_communication_at": datetime.now(UTC),
    }

    result = service.get_latest_telemetry("user-123", "XEV9S-001")

    assert result["connectivity_status"] == "online"
    assert result["is_stale"] is False


def test_ingest_telemetry_attaches_online_connectivity(
    repositories,
    valid_telemetry,
):
    from backend.app.repositories.connectivity_repository import ConnectivityStatus
    from backend.app.services.connectivity_service import (
        ConnectivityResult,
        ConnectivityTransition,
    )

    telemetry_repository, vehicle_repository = repositories
    connectivity_service = MagicMock()
    now = datetime.now(UTC)
    vehicle_repository.get_active_vehicle_by_id.return_value = {
        "vehicle_id": "XEV9S-001",
        "is_active": True,
    }
    telemetry_repository.save_telemetry.return_value = {
        "vehicle_id": "XEV9S-001",
        "received_at": now,
    }
    connectivity_service.process_communication.return_value = ConnectivityResult(
        vehicle_id="XEV9S-001",
        status=ConnectivityStatus.ONLINE,
        last_communication_at=now,
        connectivity_changed_at=now,
        transition=ConnectivityTransition.RESTORED_ONLINE,
    )
    service = TelemetryService(
        telemetry_repository,
        vehicle_repository,
        connectivity_service=connectivity_service,
    )

    result = service.ingest_telemetry(valid_telemetry)

    assert result["connectivity_status"] == "online"
    assert result["is_stale"] is False


def test_ingest_telemetry_guards_non_monotonic_odometer_across_simulator_restart(
    repositories,
    valid_telemetry,
):
    telemetry_repository, vehicle_repository = repositories
    vehicle_repository.get_active_vehicle_by_id.return_value = {
        "vehicle_id": "XEV9S-001",
        "is_active": True,
    }
    stored_docs = [
        {"vehicle_id": "XEV9S-001", "odometer_km": 150.0},
    ]

    def get_latest(vehicle_id):
        return stored_docs[-1]

    def save_tel(payload, raw_odometer_km=None):
        doc = payload.model_dump()
        if raw_odometer_km is not None:
            doc["raw_odometer_km"] = raw_odometer_km
        stored_docs.append(doc)
        return doc

    telemetry_repository.get_latest_telemetry.side_effect = get_latest
    telemetry_repository.save_telemetry.side_effect = save_tel
    trip_service = MagicMock()

    service = TelemetryService(
        telemetry_repository,
        vehicle_repository,
        trip_service=trip_service,
    )

    for raw_odo in (0.0, 0.5, 1.2):
        service.ingest_telemetry(valid_telemetry.model_copy(update={"odometer_km": raw_odo}))

    assert [d["odometer_km"] for d in stored_docs[1:]] == [150.0, 150.5, 151.2]
    trip_odos = [
        call.args[0].odometer_km for call in trip_service.process_telemetry.call_args_list
    ]
    assert trip_odos == [150.0, 150.5, 151.2]
