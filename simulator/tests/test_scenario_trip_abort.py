import json
from collections import deque
from unittest.mock import MagicMock

from simulator.communication.mqtt_handlers import publish_telemetry_and_events
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioStatus, ScenarioType
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import OperatingState, VehicleState


def _build_controller():
    state = VehicleState(vehicle_id="XEV-050", battery_percentage=80.0)
    engine = SimulationEngine(state)
    tracker = ChargingEventTracker()
    return state, ScenarioControlHandler(state, engine, tracker)


def test_stop_running_driving_scenario_queues_abort_before_parked_telemetry():
    state, controller = _build_controller()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.DRIVING_ROUTE.value}).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    controller.step(5.0)

    stop_res = controller.handle_message(b'{"action": "stop"}')
    assert stop_res["status"] == "SUCCESS"
    assert stop_res["scenario_status"] == ScenarioStatus.STOPPED.value
    assert state.operating_state == OperatingState.PARKED

    telemetry, _, _ = controller.step(5.0)
    scenario_events = deque(controller.drain_scenario_events())
    assert [e["event_type"] for e in scenario_events] == ["scenario_aborted"]

    client = MagicMock()
    client.scenario_events_topic = "xev9s/vehicles/XEV-050/scenarios/events"
    client.telemetry_topic = "xev9s/vehicles/XEV-050/telemetry"
    client.charging_events_topic = "xev9s/vehicles/XEV-050/charging/events"
    publish_telemetry_and_events(client, telemetry, deque(), scenario_events)

    topics = [call.args[0] for call in client.publish.call_args_list]
    assert topics == [client.scenario_events_topic, client.telemetry_topic]


def test_reset_running_driving_scenario_queues_abort_and_restores_parked():
    state, controller = _build_controller()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.DRIVING_ROUTE.value}).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    controller.step(5.0)

    reset_res = controller.handle_message(b'{"action": "reset"}')
    assert reset_res["status"] == "SUCCESS"
    assert reset_res["scenario_status"] == ScenarioStatus.IDLE.value
    assert state.operating_state == OperatingState.PARKED

    events = controller.drain_scenario_events()
    assert len(events) == 1
    assert events[0]["event_type"] == "scenario_aborted"
    assert events[0]["action"] == "reset"


def test_completed_journey_does_not_queue_abort_on_reset():
    _, controller = _build_controller()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.COMPLETED_JOURNEY.value}).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    for _ in range(20):
        controller.step(10.0)
        if controller.executor.manager.status == ScenarioStatus.COMPLETED:
            break

    assert controller.executor.manager.status == ScenarioStatus.COMPLETED
    controller.handle_message(b'{"action": "reset"}')
    assert controller.drain_scenario_events() == []
