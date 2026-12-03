import json
from collections import deque
from unittest.mock import MagicMock

from simulator.communication.mqtt_handlers import publish_telemetry_and_events
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioStatus, ScenarioType
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState


def _build_controller():
    state = VehicleState(vehicle_id="XEV-060", battery_percentage=50.0)
    engine = SimulationEngine(state)
    tracker = ChargingEventTracker()
    return state, tracker, ScenarioControlHandler(state, engine, tracker)


def test_charging_reset_queues_abort_with_session_and_allows_fresh_session():
    _, tracker, controller = _build_controller()
    controller.handle_message(
        json.dumps({
            "action": "select",
            "scenario": ScenarioType.CHARGING_TO_TARGET.value,
            "config": {"initial_battery_percentage": 50.0, "charging_target_percentage": 80.0},
        }).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    _, _, events1 = controller.step(60.0)
    assert events1[0]["event_type"] == "charging_started"
    first_session = events1[0]["session_id"]
    assert tracker.active_session_id == first_session

    controller.handle_message(b'{"action": "reset"}')
    assert tracker.active_session_id is None
    aborts = controller.drain_scenario_events()
    assert len(aborts) == 1
    assert aborts[0]["event_type"] == "scenario_aborted"
    assert aborts[0]["session_id"] == first_session

    # Second run creates a fresh session and abort publishes before new charging_started
    controller.handle_message(b'{"action": "start"}')
    telemetry, _, events2 = controller.step(60.0)
    assert events2[0]["event_type"] == "charging_started"
    assert events2[0]["session_id"] != first_session

    client = MagicMock()
    client.scenario_events_topic = "xev9s/vehicles/XEV-060/scenarios/events"
    client.telemetry_topic = "xev9s/vehicles/XEV-060/telemetry"
    client.charging_events_topic = "xev9s/vehicles/XEV-060/charging/events"
    publish_telemetry_and_events(client, telemetry, deque(events2), deque(aborts))
    topics = [call.args[0] for call in client.publish.call_args_list]
    assert topics == [client.scenario_events_topic, client.telemetry_topic, client.charging_events_topic]


def test_charging_stop_queues_abort_and_suppresses_disconnected_event():
    _, tracker, controller = _build_controller()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.CHARGING_TO_TARGET.value}).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    _, _, events = controller.step(60.0)
    session_id = events[0]["session_id"]

    controller.handle_message(b'{"action": "stop"}')
    assert tracker.active_session_id is None
    aborts = controller.drain_scenario_events()
    assert aborts[0]["session_id"] == session_id

    _, _, post_stop = controller.step(60.0)
    assert post_stop == []

    # Repeated reset after stop is safe and emits no extra abort
    controller.handle_message(b'{"action": "reset"}')
    assert controller.drain_scenario_events() == []


def test_charging_natural_completion_does_not_queue_abort():
    _, _, controller = _build_controller()
    controller.engine.update_charging_preferences({"target_percentage": 80.0, "stop_charging_at_target": True})
    controller.handle_message(
        json.dumps({
            "action": "select",
            "scenario": ScenarioType.CHARGING_TO_TARGET.value,
            "config": {"initial_battery_percentage": 79.0, "charging_target_percentage": 80.0},
        }).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    controller.step(60.0)
    _, _, final_events = controller.step(600.0)
    assert controller.executor.manager.status == ScenarioStatus.COMPLETED
    assert final_events[-1]["event_type"] == "completed"

    controller.handle_message(b'{"action": "reset"}')
    assert controller.drain_scenario_events() == []


def test_runtime_charging_interruption_emits_started_then_interrupted_same_session():
    state, _, controller = _build_controller()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.CHARGING_INTERRUPTION.value}).encode()
    )
    _, _, idle_events = controller.step(5.0)
    assert idle_events == []

    controller.handle_message(b'{"action": "start"}')
    telemetry, _, events = controller.step(5.0)

    assert [e["event_type"] for e in events] == ["charging_started", "interrupted"]
    assert events[0]["session_id"] == events[1]["session_id"]
    assert telemetry["operating_state"] == "interrupted"
    assert state.operating_state.value == "interrupted"
    assert controller.executor.manager.status == ScenarioStatus.COMPLETED

    # Subsequent ticks emit no duplicate events
    _, _, follow_up_events = controller.step(5.0)
    assert follow_up_events == []

