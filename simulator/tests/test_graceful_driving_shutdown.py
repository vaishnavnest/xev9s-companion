import json
from collections import deque
from unittest.mock import MagicMock, patch

from simulator import mqtt_main
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioType
from simulator.telemetry.outbox import TelemetryOutbox
from simulator.vehicle.backend_client import BackendAuthError, BackendUnavailableError
from simulator.vehicle.shutdown import SimulatorShutdown
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator, compute_state_hash
from simulator.vehicle.state_persistence import load_persisted_state


def _mock_mqtt_client(vehicle_id: str = "XEV-001") -> MagicMock:
    client = MagicMock()
    client.is_connected = True
    client.telemetry_topic = f"xev9s/vehicles/{vehicle_id}/telemetry"
    client.scenario_events_topic = f"xev9s/vehicles/{vehicle_id}/scenarios/events"
    client.charging_events_topic = f"xev9s/vehicles/{vehicle_id}/charging/events"
    return client


def test_ctrl_c_during_driving_parks_persists_and_publishes_final_telemetry(tmp_path, monkeypatch):
    monkeypatch.setenv("SIMULATOR_STATE_DIR", str(tmp_path))
    backend_client = MagicMock()
    backend_client.authenticate.return_value = "sim-jwt"
    backend_client.get_vehicle_state.return_value = None

    state = VehicleState(vehicle_id="XEV-001", battery_percentage=80.0)
    coordinator = StateCoordinator(state)
    engine = SimulationEngine(state, coordinator=coordinator)
    mqtt_client = _mock_mqtt_client("XEV-001")
    components = (state, MagicMock(), MagicMock(simulation_engine=engine), mqtt_client)

    with (
        patch.object(mqtt_main, "build_backend_client_from_env", return_value=(backend_client, "secret")),
        patch.object(mqtt_main, "create_mqtt_simulator", return_value=components),
        patch.object(mqtt_main.time, "sleep", side_effect=[None, KeyboardInterrupt]),
    ):
        mqtt_main.run_mqtt_simulator("XEV-001", telemetry_interval=5.0, scenario=ScenarioType.DRIVING_ROUTE)

    assert state.operating_state == OperatingState.PARKED
    assert state.speed_kph == 0.0
    assert state.charging_power_kw == 0.0

    persisted = load_persisted_state("XEV-001", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["operating_state"] == "parked"
    assert persisted["speed_kph"] == 0.0
    assert persisted["state_version"] == state.state_version
    assert persisted["state_hash"] == compute_state_hash(state)

    last_put_snapshot = backend_client.put_vehicle_state.call_args_list[-1].args[1]
    assert last_put_snapshot.operating_state == OperatingState.PARKED
    assert last_put_snapshot.state_version == state.state_version

    scenario_msgs = [json.loads(c.args[1]) for c in mqtt_client.publish.call_args_list if c.args[0] == mqtt_client.scenario_events_topic]
    telemetry_msgs = [json.loads(c.args[1]) for c in mqtt_client.publish.call_args_list if c.args[0] == mqtt_client.telemetry_topic]
    assert not any(m["event_type"] == "scenario_aborted" for m in scenario_msgs)
    assert telemetry_msgs[-1]["operating_state"] == "parked"
    assert telemetry_msgs[-1]["speed_kph"] == 0.0
    assert telemetry_msgs[-1]["state_hash"] == compute_state_hash(state)
    mqtt_client.disconnect.assert_called_once()


def test_ctrl_c_retains_parked_state_in_outbox_when_backend_unavailable(tmp_path, monkeypatch):
    monkeypatch.setenv("SIMULATOR_STATE_DIR", str(tmp_path))
    backend_client = MagicMock()
    backend_client.authenticate.return_value = "sim-jwt"
    backend_client.get_vehicle_state.return_value = None
    backend_client.put_vehicle_state.side_effect = [None, BackendUnavailableError("down"), BackendAuthError("expired")]

    state = VehicleState(vehicle_id="XEV-002", battery_percentage=75.0)
    engine = SimulationEngine(state)
    mqtt_client = _mock_mqtt_client("XEV-002")
    components = (state, MagicMock(), MagicMock(simulation_engine=engine), mqtt_client)

    with (
        patch.object(mqtt_main, "build_backend_client_from_env", return_value=(backend_client, "secret")),
        patch.object(mqtt_main, "create_mqtt_simulator", return_value=components),
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
    ):
        mqtt_main.run_mqtt_simulator("XEV-002", telemetry_interval=5.0, scenario=ScenarioType.DRIVING_ROUTE)

    persisted = load_persisted_state("XEV-002", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["operating_state"] == "parked"
    assert persisted["speed_kph"] == 0.0
    mqtt_client.disconnect.assert_called_once()


def test_shutdown_cleans_up_after_mqtt_failure_and_is_idempotent(tmp_path):
    state = VehicleState(vehicle_id="XEV-003", operating_state=OperatingState.DRIVING, speed_kph=45.0, state_version=3)
    coordinator = StateCoordinator(state)
    engine = SimulationEngine(state, coordinator=coordinator)
    controller = ScenarioControlHandler(state, engine, coordinator=coordinator)
    mqtt_client = _mock_mqtt_client("XEV-003")
    mqtt_client.publish.side_effect = RuntimeError("broker down")
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    publisher = MagicMock()

    shutdown = SimulatorShutdown(
        state, coordinator, controller, lambda: None, publisher,
        mqtt_client, outbox, deque(), deque(),
    )

    assert shutdown.execute() is True
    assert state.operating_state == OperatingState.PARKED
    assert state.speed_kph == 0.0
    assert state.state_version == 4
    mqtt_client.disconnect.assert_called_once()
    assert outbox._conn is None

    assert shutdown.execute() is False
    assert state.state_version == 4
    mqtt_client.disconnect.assert_called_once()


def test_shutdown_does_not_stop_legitimate_non_scenario_charging(tmp_path):
    state = VehicleState(
        vehicle_id="XEV-004",
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
        charging_power_kw=7.2,
        state_version=2,
    )
    coordinator = StateCoordinator(state)
    engine = SimulationEngine(state, coordinator=coordinator)
    controller = ScenarioControlHandler(state, engine, coordinator=coordinator)
    mqtt_client = _mock_mqtt_client("XEV-004")
    outbox = TelemetryOutbox(tmp_path / "outbox.db")

    shutdown = SimulatorShutdown(
        state, coordinator, controller, lambda: None, MagicMock(),
        mqtt_client, outbox, deque(), deque(),
    )
    assert shutdown.execute() is True
    assert state.operating_state == OperatingState.CHARGING
    assert state.charging_power_kw == 7.2
    assert state.state_version == 2
    mqtt_client.disconnect.assert_called_once()
    assert outbox._conn is None


def test_shutdown_cleans_up_when_stop_mutate_and_disconnect_fail(tmp_path):
    state = VehicleState(vehicle_id="XEV-005", operating_state=OperatingState.DRIVING, speed_kph=50.0)
    coordinator = MagicMock(wraps=StateCoordinator(state))
    coordinator.mutate.side_effect = RuntimeError("mutate failed")
    controller = MagicMock()
    controller.stop_if_running.side_effect = RuntimeError("stop failed")
    mqtt_client = _mock_mqtt_client("XEV-005")
    mqtt_client.disconnect.side_effect = RuntimeError("disconnect failed")
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    persist_fn = MagicMock()

    shutdown = SimulatorShutdown(
        state, coordinator, controller, persist_fn, MagicMock(),
        mqtt_client, outbox, deque(), deque(),
    )
    assert shutdown.execute() is True
    persist_fn.assert_called_once()
    mqtt_client.disconnect.assert_called_once()
    assert outbox._conn is None


def test_shutdown_waits_for_pending_ack_and_handles_timeout(tmp_path):
    state = VehicleState(vehicle_id="XEV-006", operating_state=OperatingState.PARKED)
    coordinator = StateCoordinator(state)
    controller = ScenarioControlHandler(state, SimulationEngine(state, coordinator=coordinator), coordinator=coordinator)
    mqtt_client = _mock_mqtt_client("XEV-006")
    outbox = TelemetryOutbox(tmp_path / "ack_wait.db")
    outbox.enqueue("evt-wait", "XEV-006", {"vehicle_id": "XEV-006"})
    checks = {"n": 0}

    def _delete_on_second_poll(_secs):
        checks["n"] += 1
        if checks["n"] >= 2:
            outbox.delete_acknowledged("evt-wait", "XEV-006")

    shutdown = SimulatorShutdown(state, coordinator, controller, lambda: None, MagicMock(), mqtt_client, outbox, deque(), deque())
    with patch("simulator.vehicle.shutdown.time.sleep", side_effect=_delete_on_second_poll):
        assert shutdown.execute() is True
    assert checks["n"] == 2
    assert outbox._conn is None

    outbox2 = TelemetryOutbox(tmp_path / "ack_timeout.db")
    outbox2.enqueue("evt-stay", "XEV-006", {"vehicle_id": "XEV-006"})
    shutdown2 = SimulatorShutdown(state, coordinator, controller, lambda: None, MagicMock(), mqtt_client, outbox2, deque(), deque())
    with patch("simulator.vehicle.shutdown.time.monotonic", side_effect=[0.0, 0.1, 2.0]), patch("simulator.vehicle.shutdown.time.sleep"):
        assert shutdown2.execute() is True
    assert outbox2._conn is None
    reopened = TelemetryOutbox(tmp_path / "ack_timeout.db")
    assert reopened.count_pending("XEV-006") == 1
    reopened.close()
