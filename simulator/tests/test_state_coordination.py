import json

import pytest

from simulator.communication.message_handler import MQTTMessageHandler
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator, compute_state_hash
from simulator.vehicle.state_manager import VehicleStateManager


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
