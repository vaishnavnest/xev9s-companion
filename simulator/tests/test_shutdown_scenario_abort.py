import json
from collections import deque
from unittest.mock import MagicMock

from simulator.mqtt_cli import create_scenario_executor
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioType
from simulator.telemetry.outbox import TelemetryOutbox
from simulator.vehicle.shutdown import SimulatorShutdown
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator


def _mock_mqtt_client(vehicle_id: str) -> MagicMock:
    client = MagicMock()
    client.is_connected = True
    client.telemetry_topic = f"xev9s/vehicles/{vehicle_id}/telemetry"
    client.scenario_events_topic = f"xev9s/vehicles/{vehicle_id}/scenarios/events"
    client.charging_events_topic = f"xev9s/vehicles/{vehicle_id}/charging/events"
    return client


def test_shutdown_still_emits_abort_for_charging_scenario(tmp_path):
    state = VehicleState(vehicle_id="XEV-007", battery_percentage=50.0)
    coordinator = StateCoordinator(state)
    engine = SimulationEngine(state, coordinator=coordinator)
    executor = create_scenario_executor(state, ScenarioType.CHARGING_TO_TARGET, engine=engine)
    controller = ScenarioControlHandler(state, engine, executor=executor, coordinator=coordinator)
    executor.start()
    mqtt_client = _mock_mqtt_client("XEV-007")
    outbox = TelemetryOutbox(tmp_path / "charging_shutdown.db")
    publisher = MagicMock()

    shutdown = SimulatorShutdown(
        state, coordinator, controller, lambda: None, publisher,
        mqtt_client, outbox, deque(), deque(),
    )
    assert shutdown.execute() is True
    scenario_msgs = [
        json.loads(c.args[1])
        for c in mqtt_client.publish.call_args_list
        if c.args[0] == mqtt_client.scenario_events_topic
    ]
    assert any(m["event_type"] == "scenario_aborted" for m in scenario_msgs)


def test_explicit_mqtt_stop_and_reset_still_emit_scenario_aborted():
    for action in ("stop", "reset"):
        state = VehicleState(vehicle_id="XEV-008", battery_percentage=80.0)
        coordinator = StateCoordinator(state)
        engine = SimulationEngine(state, coordinator=coordinator)
        executor = create_scenario_executor(state, ScenarioType.DRIVING_ROUTE, engine=engine)
        controller = ScenarioControlHandler(state, engine, executor=executor, coordinator=coordinator)
        executor.start()

        res = controller.handle_message(json.dumps({"action": action}).encode())
        assert res["status"] == "SUCCESS"
        events = controller.drain_scenario_events()
        assert any(e["event_type"] == "scenario_aborted" and e["action"] == action for e in events)
