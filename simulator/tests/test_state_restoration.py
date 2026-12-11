from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest

from simulator.vehicle.backend_client import (
    BackendAuthError,
    BackendClient,
    BackendUnavailableError,
    VehicleInactiveError,
)
from simulator.vehicle.startup_restorer import restore_and_normalize_state
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_persistence import (
    load_persisted_state,
    save_persisted_state,
)


def test_restore_initializes_defaults_only_on_exact_404(tmp_path):
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = None

    state, coordinator, token = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert token == "sim-jwt"
    assert state.battery_percentage == 80.0
    assert coordinator.snapshot().state_version == 0
    client.put_vehicle_state.assert_called_once()
    assert load_persisted_state("XEV9S000007", state_dir=tmp_path) is not None


@pytest.mark.parametrize(
    "exc_cls",
    [BackendUnavailableError, BackendAuthError, VehicleInactiveError],
)
def test_restore_fails_safely_without_default_init(tmp_path, exc_cls):
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.side_effect = exc_cls("failure")

    with pytest.raises(exc_cls):
        restore_and_normalize_state(
            vehicle_id="XEV9S000007",
            backend_client=client,
            simulator_secret="test-test-test-test",  # gitleaks:allow
            state_dir=tmp_path,
        )
    client.put_vehicle_state.assert_not_called()


def test_restore_replays_newer_local_outbox_and_normalizes(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=61.0,
        odometer_km=512.4,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
        charging_power_kw=7.2,
        is_locked=False,
        state_version=9,
    )
    save_persisted_state(local, state_dir=tmp_path)

    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = {
        "vehicle_id": "XEV9S000007",
        "battery_percentage": 65.0,
        "estimated_range_km": 240.0,
        "odometer_km": 500.0,
        "operating_state": "parked",
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "speed_kph": 0.0,
        "is_locked": True,
        "cabin_preconditioning_active": False,
        "state_version": 7,
        "updated_at": datetime.now(UTC).isoformat(),
    }

    state, _, _ = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert state.battery_percentage == 61.0
    assert state.odometer_km == 512.4
    assert state.operating_state == OperatingState.PARKED
    assert state.charging_status == ChargingStatus.DISCONNECTED
    assert state.state_version == 10
    client.put_vehicle_state.assert_called_once()
