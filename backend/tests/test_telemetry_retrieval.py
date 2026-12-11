from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import VehicleAccessDeniedError
from backend.app.services.telemetry_service import TelemetryService


def test_get_latest_telemetry_success(telemetry_service, repositories):
    telemetry_repository, vehicle_repository = repositories
    expected = {"vehicle_id": "XEV9S-001"}
    vehicle_repository.is_vehicle_associated_with_user.return_value = True
    telemetry_repository.get_latest_telemetry.return_value = expected

    result = telemetry_service.get_latest_telemetry("user-123", " XEV9S-001 ")

    assert result == expected
    vehicle_repository.is_vehicle_associated_with_user.assert_called_once_with(
        "user-123", "XEV9S-001"
    )
    telemetry_repository.get_latest_telemetry.assert_called_once_with("XEV9S-001")


def test_get_latest_telemetry_access_denied(telemetry_service, repositories):
    telemetry_repository, vehicle_repository = repositories
    vehicle_repository.is_vehicle_associated_with_user.return_value = False

    with pytest.raises(VehicleAccessDeniedError):
        telemetry_service.get_latest_telemetry("user-123", "XEV9S-001")

    telemetry_repository.get_latest_telemetry.assert_not_called()


def test_get_telemetry_history_success(telemetry_service, repositories):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time + timedelta(hours=1)
    expected = [{"vehicle_id": "XEV9S-001"}]
    vehicle_repository.is_vehicle_associated_with_user.return_value = True
    telemetry_repository.get_telemetry_history.return_value = expected

    result = telemetry_service.get_telemetry_history(
        "user-123", "XEV9S-001", start_time, end_time, limit=50
    )

    assert result == expected
    telemetry_repository.get_telemetry_history.assert_called_once_with(
        "XEV9S-001", start_time, end_time, 50
    )


def test_get_telemetry_history_invalid_time_range(telemetry_service, repositories):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time - timedelta(hours=1)

    with pytest.raises(ValueError, match="Start time must be before end time"):
        telemetry_service.get_telemetry_history(
            "user-123", "XEV9S-001", start_time, end_time
        )

    vehicle_repository.is_vehicle_associated_with_user.assert_not_called()
    telemetry_repository.get_telemetry_history.assert_not_called()


@pytest.mark.parametrize("limit", [0, 1001])
def test_get_telemetry_history_invalid_limit(telemetry_service, repositories, limit):
    telemetry_repository, vehicle_repository = repositories
    start_time = datetime.now(UTC)
    end_time = start_time + timedelta(hours=1)

    with pytest.raises(ValueError, match="Limit must be between 1 and 1000"):
        telemetry_service.get_telemetry_history(
            "user-123", "XEV9S-001", start_time, end_time, limit
        )

    vehicle_repository.is_vehicle_associated_with_user.assert_not_called()
    telemetry_repository.get_telemetry_history.assert_not_called()


def test_get_latest_telemetry_attaches_connectivity_from_service(repositories):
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
