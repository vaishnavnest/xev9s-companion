import json

from simulator.communication.message_handler import MQTTMessageHandler
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.models import ScenarioStatus, ScenarioType
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_manager import VehicleStateManager


def _build_runtime():
    state = VehicleState(vehicle_id="XEV-070", battery_percentage=80.0)
    engine = SimulationEngine(state)
    tracker = ChargingEventTracker()
    controller = ScenarioControlHandler(state, engine, tracker)
    msg_handler = MQTTMessageHandler(state, VehicleStateManager(state))
    return state, controller, msg_handler


def test_runtime_remote_op_success_defers_to_mqtt_command_flow():
    state, controller, msg_handler = _build_runtime()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.REMOTE_OP_SUCCESS.value}).encode()
    )
    assert state.is_locked is True

    start_res = controller.handle_message(b'{"action": "start"}')
    assert start_res["scenario_status"] == ScenarioStatus.COMPLETED.value
    assert state.is_locked is True

    events = controller.drain_scenario_events()
    assert [e["event_type"] for e in events] == ["scenario_remote_op_requested"]
    assert events[0]["operation"] == "UNLOCK"

    cmd_res = msg_handler.handle_message(
        json.dumps({"command_id": "cmd-1", "operation": events[0]["operation"]}).encode()
    )
    assert cmd_res["status"] == "SUCCESS"
    assert state.is_locked is False


def test_runtime_remote_op_failure_defers_to_mqtt_command_flow():
    state, controller, msg_handler = _build_runtime()
    controller.handle_message(
        json.dumps({"action": "select", "scenario": ScenarioType.REMOTE_OP_FAILURE.value}).encode()
    )
    assert state.is_locked is True

    controller.handle_message(b'{"action": "start"}')
    events = controller.drain_scenario_events()
    assert [e["event_type"] for e in events] == ["scenario_remote_op_requested"]
    assert events[0]["operation"] == "LOCK"

    cmd_res = msg_handler.handle_message(
        json.dumps({"command_id": "cmd-2", "operation": events[0]["operation"]}).encode()
    )
    assert cmd_res["status"] == "FAILED"
    assert state.is_locked is True


def test_low_battery_scenario_emits_threshold_and_crosses_on_start_and_reset():
    state, controller, _ = _build_runtime()
    controller.handle_message(
        json.dumps({
            "action": "select",
            "scenario": ScenarioType.LOW_BATTERY.value,
            "config": {"initial_battery_percentage": 35.0, "battery_alert_threshold": 30.0},
        }).encode()
    )
    events = controller.drain_scenario_events()
    assert events[0]["event_type"] == "scenario_low_battery_configured"
    assert events[0]["threshold"] == 30.0
    assert state.battery_percentage > 30.0

    controller.handle_message(b'{"action": "start"}')
    assert state.battery_percentage == 29.0

    controller.handle_message(b'{"action": "reset"}')
    assert state.battery_percentage > 30.0
    controller.handle_message(b'{"action": "start"}')
    assert state.battery_percentage == 29.0
