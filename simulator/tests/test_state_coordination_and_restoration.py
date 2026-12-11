import json
from datetime import UTC, datetime
from unittest.mock import MagicMock, patch

import pytest

from simulator.communication.message_handler import MQTTMessageHandler
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.vehicle.backend_client import (
    BackendAuthError,
    BackendClient,
    BackendUnavailableError,
    VehicleInactiveError,
)
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.startup_restorer import (
    restore_and_normalize_state,
)
from simulator.vehicle.state import (
    ChargingStatus,
    OperatingState,
    VehicleState,
)
from simulator.vehicle.state_coordinator import (
    StateCoordinator,
    compute_state_hash,
)
from simulator.vehicle.state_manager import VehicleStateManager
from simulator.vehicle.state_persistence import (
    load_persisted_state,
    save_persisted_state,
)


def test_coordinator_shared_lock_immutable_snapshot_and_versioning():
    state = VehicleState(vehicle_id="XEV9S000007", battery_percentage=75.0)
    coordinator = StateCoordinator(state)
    manager = VehicleStateManager(state, coordinator=coordinator)
    engine = SimulationEngine(state, coordinator=coordinator)
    ctrl = ScenarioControlHandler(state, engine, coordinator=coordinator)
    mutated_calls = []
    handler = MQTTMessageHandler(
        state,
        manager,
        coordinator=coordinator,
        on_state_mutated=lambda: mutated_calls.append(coordinator.snapshot()),
    )

    assert manager._lock is coordinator.lock
    assert engine._lock is coordinator.lock
    assert ctrl._lock is coordinator.lock
    assert handler._command_lock is coordinator.lock

    snap0 = coordinator.snapshot()
    assert snap0.state_version == 0
    with pytest.raises(AttributeError):
        snap0.battery_percentage = 10.0  # type: ignore[misc]

    resp = handler.handle_message(
        json.dumps({"command_id": "cmd-1", "operation": "UNLOCK"}).encode("utf-8")
    )
    assert resp["status"] == "SUCCESS"
    assert len(mutated_calls) == 1
    assert mutated_calls[0].state_version == 1
    assert mutated_calls[0].is_locked is False
    assert mutated_calls[0].state_hash == compute_state_hash(state)


def test_normalize_transient_state_resets_driving_and_charging():
    state = VehicleState(
        vehicle_id="XEV9S000007",
        operating_state=OperatingState.DRIVING,
        speed_kph=62.5,
        state_version=4,
    )
    coordinator = StateCoordinator(state)

    changed = coordinator.normalize_transient_state()

    assert changed is True
    assert state.operating_state == OperatingState.PARKED
    assert state.charging_status == ChargingStatus.DISCONNECTED
    assert state.speed_kph == 0.0
    assert state.charging_power_kw == 0.0
    assert state.state_version == 5
    assert coordinator.normalize_transient_state() is False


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


def _remote_record(
    *,
    odometer_km: float = 5.1655,
    state_version: int = 39,
) -> dict:
    record = {
        "vehicle_id": "XEV9S000007",
        "battery_percentage": 78.8976,
        "estimated_range_km": 295.8662,
        "odometer_km": odometer_km,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "speed_kph": 0.0,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
        "state_version": state_version,
        "updated_at": datetime.now(UTC).isoformat(),
    }
    record["state_hash"] = compute_state_hash(record)
    return record


def test_restore_overwrites_stale_local_when_backend_version_is_newer(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=4.1332,
        latitude=12.9716,
        longitude=77.5946,
        state_version=35,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    state, _, _ = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    persisted = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["state_version"] == 39
    assert persisted["odometer_km"] == 5.1655
    assert persisted["state_hash"] == remote["state_hash"]
    client.put_vehicle_state.assert_not_called()


def test_restore_overwrites_local_when_versions_equal_and_hashes_differ(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=4.1332,
        latitude=12.9716,
        longitude=77.5946,
        state_version=39,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    state, _, _ = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    persisted = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["odometer_km"] == 5.1655
    assert persisted["state_hash"] == remote["state_hash"]
    client.put_vehicle_state.assert_not_called()


def test_restore_skips_disk_write_when_versions_and_hashes_match(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=5.1655,
        latitude=12.9716,
        longitude=77.5946,
        state_version=39,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    with patch("simulator.vehicle.startup_restorer.save_persisted_state") as mock_save:
        state, _, _ = restore_and_normalize_state(
            vehicle_id="XEV9S000007",
            backend_client=client,
            simulator_secret="test-test-test-test",  # gitleaks:allow
            state_dir=tmp_path,
        )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    mock_save.assert_not_called()
    client.put_vehicle_state.assert_not_called()
