import json
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import MagicMock

from simulator.communication.mqtt_handlers import handle_mqtt_command
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioStatus, ScenarioType
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState


def _build_controller():
    state = VehicleState(vehicle_id="XEV-030", battery_percentage=70.0)
    engine = SimulationEngine(state)
    tracker = ChargingEventTracker()
    return state, engine, tracker, ScenarioControlHandler(state, engine, tracker)


def test_runtime_select_start_stop_and_reset_lifecycle():
    state, _engine, tracker, controller = _build_controller()

    select_res = controller.handle_message(
        json.dumps(
            {
                "action": "select",
                "scenario": "charging_to_target",
                "config": {
                    "initial_battery_percentage": 60.0,
                    "charging_target_percentage": 80.0,
                },
            }
        ).encode("utf-8")
    )
    assert select_res["status"] == "SUCCESS"
    assert select_res["scenario"] == ScenarioType.CHARGING_TO_TARGET.value
    assert state.battery_percentage == 60.0

    start_res = controller.handle_message(b'{"action": "start"}')
    assert start_res["status"] == "SUCCESS"
    assert start_res["scenario_status"] == ScenarioStatus.RUNNING.value

    _, _, events = controller.step(60.0)
    assert events[0]["event_type"] == "charging_started"
    assert tracker.active_session_id is not None

    reset_res = controller.handle_message(b'{"action": "reset"}')
    assert reset_res["status"] == "SUCCESS"
    assert reset_res["scenario_status"] == ScenarioStatus.IDLE.value
    assert state.battery_percentage == 60.0
    assert tracker.active_session_id is None

    # After reset, stopping/advancing does not emit false completed/disconnected events.
    _, _, post_reset_events = controller.step(60.0)
    assert post_reset_events == []

    # Start and stop cleanly
    assert controller.handle_message(b'{"action": "start"}')["status"] == "SUCCESS"
    stop_res = controller.handle_message(b'{"action": "stop"}')
    assert stop_res["status"] == "SUCCESS"
    assert stop_res["scenario_status"] == ScenarioStatus.STOPPED.value
    assert state.operating_state == OperatingState.PARKED


def test_runtime_control_rejects_invalid_requests_without_corrupting_state():
    state, _, _, controller = _build_controller()

    assert controller.handle_message(b"not-json")["status"] == "FAILED"
    assert controller.handle_message(b"[]")["status"] == "FAILED"
    assert controller.handle_message(b'{"action": "unknown"}')["status"] == "FAILED"
    assert controller.handle_message(b'{"action": "start"}')["status"] == "FAILED"
    assert (
        controller.handle_message(
            json.dumps({"action": "select", "scenario": "NO_SUCH"}).encode("utf-8")
        )["status"]
        == "FAILED"
    )

    # Select and start a valid scenario, then verify selecting another while running fails.
    controller.handle_message(
        json.dumps({"action": "select", "scenario": "LOW_BATTERY"}).encode("utf-8")
    )
    controller.handle_message(b'{"action": "start"}')
    saved_battery = state.battery_percentage

    blocked = controller.handle_message(
        json.dumps({"action": "select", "scenario": "PARKED_BATTERY_LEVEL"}).encode("utf-8")
    )
    assert blocked["status"] == "FAILED"
    assert controller.executor.manager.selected_scenario == ScenarioType.LOW_BATTERY
    assert state.battery_percentage == saved_battery
    assert state.charging_status == ChargingStatus.DISCONNECTED


def test_handle_mqtt_command_routes_scenario_control_topic():
    _, _, _, controller = _build_controller()
    handler = MagicMock()
    client = MagicMock()
    client.command_topic = "xev9s/vehicles/XEV-030/commands"
    client.charging_preferences_topic = "xev9s/vehicles/XEV-030/charging/preferences"
    client.scenario_control_topic = "xev9s/vehicles/XEV-030/scenarios/control"

    handle_mqtt_command(
        client.scenario_control_topic,
        b'{"action": "select", "scenario": "parked_battery_level"}',
        handler,
        client,
        scenario_control=controller,
    )

    handler.handle_message.assert_not_called()
    assert controller.executor is not None
    assert controller.executor.manager.selected_scenario == ScenarioType.PARKED_BATTERY_LEVEL


def test_idle_scenario_does_not_advance_or_emit_charging_events():
    state, _engine, tracker, controller = _build_controller()
    controller.handle_message(
        json.dumps(
            {
                "action": "select",
                "scenario": "CHARGING_TO_TARGET",
                "config": {"initial_battery_percentage": 55.0, "charging_target_percentage": 80.0},
            }
        ).encode("utf-8")
    )

    telemetry, _, events = controller.step(600.0)
    assert telemetry["battery_percentage"] == 55.0
    assert state.battery_percentage == 55.0
    assert events == []
    assert tracker.active_session_id is None

    # Starting allows normal progression and respects custom telemetry_fn.
    controller.handle_message(b'{"action": "start"}')
    custom_fn = MagicMock(return_value={"custom": True})
    telemetry2, _, events2 = controller.step(600.0, telemetry_fn=custom_fn)
    custom_fn.assert_called_once_with(state)
    assert telemetry2 == {"custom": True}
    assert state.battery_percentage > 55.0
    assert [e["event_type"] for e in events2] == ["charging_started"]


def test_concurrent_step_and_control_commands_are_thread_safe():
    _, _, _, controller = _build_controller()
    controller.handle_message(
        json.dumps(
            {
                "action": "select",
                "scenario": "CHARGING_TO_TARGET",
                "config": {"initial_battery_percentage": 40.0, "charging_target_percentage": 90.0},
            }
        ).encode("utf-8")
    )
    controller.handle_message(b'{"action": "start"}')

    def stepper() -> None:
        for _ in range(30):
            controller.step(5.0)

    def toggler() -> None:
        for _ in range(15):
            controller.handle_message(b'{"action": "reset"}')
            controller.handle_message(b'{"action": "start"}')

    with ThreadPoolExecutor(max_workers=2) as pool:
        f1 = pool.submit(stepper)
        f2 = pool.submit(toggler)
        f1.result(timeout=5)
        f2.result(timeout=5)

    controller.stop_if_running()
    assert controller.executor.manager.status == ScenarioStatus.STOPPED
