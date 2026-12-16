from unittest.mock import MagicMock

import pytest

from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.execution_models import ConnectivityStatus
from simulator.telemetry.generator import generate_telemetry
from simulator.vehicle.backend_client import (
    BackendAuthError,
    BackendClient,
    BackendUnavailableError,
    StateConflictError,
    VehicleInactiveError,
)
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.startup_restorer import (
    persist_state_snapshot,
    restore_and_normalize_state,
)
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator, compute_state_hash
from simulator.vehicle.state_persistence import (
    load_persisted_state,
    save_persisted_state,
)


def test_persist_state_snapshot_writes_outbox_before_put_failure(tmp_path):
    state = VehicleState(vehicle_id="XEV9S000007", battery_percentage=55.0, state_version=3)
    coordinator = StateCoordinator(state)
    client = MagicMock(spec=BackendClient)
    client.put_vehicle_state.side_effect = BackendUnavailableError("offline")

    ok = persist_state_snapshot(coordinator, client, "tok", state_dir=tmp_path)

    assert ok is False
    loaded = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert loaded is not None
    assert loaded["state_version"] == 3
    assert loaded["battery_percentage"] == 55.0


def test_backend_client_http_error_mapping(monkeypatch):
    bc = BackendClient("http://localhost:8000")

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (401, {}))
    with pytest.raises(BackendAuthError):
        bc.authenticate("XEV9S000007", "bad")

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (403, {}))
    with pytest.raises(VehicleInactiveError):
        bc.get_vehicle_state("XEV9S000007", "tok")

    monkeypatch.setattr(
        bc, "_request_json", lambda *a, **kw: (404, {"error": {"code": "VEHICLE_STATE_NOT_FOUND"}})
    )
    assert bc.get_vehicle_state("XEV9S000007", "tok") is None

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (409, {"detail": "stale"}))
    snap = StateCoordinator(VehicleState(vehicle_id="XEV9S000007")).snapshot()
    with pytest.raises(StateConflictError):
        bc.put_vehicle_state("XEV9S000007", snap, "tok")


def test_restore_parked_preserves_coordinates_and_version_and_hash(tmp_path):
    original = VehicleState(
        vehicle_id="XEV9S000007", battery_percentage=72.5, odometer_km=120.4,
        latitude=13.05, longitude=77.65, state_version=15,
    )
    save_persisted_state(StateCoordinator(original).snapshot(), state_dir=tmp_path)

    restored, coordinator, _ = restore_and_normalize_state(
        "XEV9S000007", default_latitude=12.9716, default_longitude=77.5946, state_dir=tmp_path,
    )

    assert restored.latitude == 13.05
    assert restored.longitude == 77.65
    assert restored.state_version == 15
    assert compute_state_hash(restored) == compute_state_hash(original)
    controller = ScenarioControlHandler(restored, SimulationEngine(restored, coordinator=coordinator), coordinator=coordinator)
    telemetry, conn, _ = controller.step(5.0, telemetry_fn=generate_telemetry)
    assert conn == ConnectivityStatus.ONLINE
    assert telemetry["state_version"] == 15
    assert telemetry["state_hash"] == compute_state_hash(original)


def test_restore_driving_normalizes_and_increments_version_once(tmp_path):
    driving = VehicleState(
        vehicle_id="XEV9S000007", operating_state=OperatingState.DRIVING,
        speed_kph=55.0, latitude=12.99, longitude=77.61, state_version=20,
    )
    save_persisted_state(StateCoordinator(driving).snapshot(), state_dir=tmp_path)

    restored, _, _ = restore_and_normalize_state(
        "XEV9S000007", default_latitude=12.9716, default_longitude=77.5946, state_dir=tmp_path,
    )

    assert restored.operating_state == OperatingState.PARKED
    assert restored.speed_kph == 0.0
    assert restored.latitude == 12.99
    assert restored.longitude == 77.61
    assert restored.state_version == 21


def test_restore_charging_normalizes_and_increments_version_once(tmp_path):
    charging = VehicleState(
        vehicle_id="XEV9S000007", operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING, charging_power_kw=7.2,
        latitude=12.9716, longitude=77.5946, state_version=30,
    )
    save_persisted_state(StateCoordinator(charging).snapshot(), state_dir=tmp_path)

    restored, _, _ = restore_and_normalize_state(
        "XEV9S000007", default_latitude=12.9716, default_longitude=77.5946, state_dir=tmp_path,
    )

    assert restored.operating_state == OperatingState.PARKED
    assert restored.charging_status == ChargingStatus.DISCONNECTED
    assert restored.charging_power_kw == 0.0
    assert restored.state_version == 31


def test_restore_cli_override_increments_version(tmp_path):
    parked = VehicleState(
        vehicle_id="XEV9S000007", battery_percentage=80.0, is_locked=True,
        latitude=12.9716, longitude=77.5946, state_version=40,
    )
    save_persisted_state(StateCoordinator(parked).snapshot(), state_dir=tmp_path)

    restored, _, _ = restore_and_normalize_state(
        "XEV9S000007", default_latitude=12.9716, default_longitude=77.5946,
        initial_battery_percentage=50.0, state_dir=tmp_path,
    )

    assert restored.battery_percentage == 50.0
    assert restored.state_version == 41
