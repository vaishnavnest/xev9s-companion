import json
from unittest.mock import MagicMock, patch

from simulator import mqtt_main
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_manager import VehicleStateManager


def test_non_scenario_tick_advances_driving_vehicle():
    state = VehicleState(
        vehicle_id="XEV-040",
        battery_percentage=80.0,
        operating_state=OperatingState.DRIVING,
    )
    client = MagicMock(is_connected=True)
    client.telemetry_topic = "xev9s/vehicles/XEV-040/telemetry"
    client.charging_events_topic = "xev9s/vehicles/XEV-040/charging/events"
    components = (state, VehicleStateManager(state), MagicMock(), client)

    with (
        patch.object(mqtt_main, "create_mqtt_simulator", return_value=components),
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
    ):
        mqtt_main.run_mqtt_simulator("XEV-040", telemetry_interval=60.0, scenario=None)

    published = next(
        json.loads(call.args[1])
        for call in client.publish.call_args_list
        if call.args[0] == client.telemetry_topic
    )
    assert published["odometer_km"] > 0.0
    assert published["battery_percentage"] < 80.0
    assert published["speed_kph"] > 0.0


def test_non_scenario_tick_advances_charging_vehicle():
    state = VehicleState(
        vehicle_id="XEV-041",
        battery_percentage=50.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
        charging_power_kw=7.2,
    )
    client = MagicMock(is_connected=True)
    client.telemetry_topic = "xev9s/vehicles/XEV-041/telemetry"
    client.charging_events_topic = "xev9s/vehicles/XEV-041/charging/events"
    components = (state, VehicleStateManager(state), MagicMock(), client)

    with (
        patch.object(mqtt_main, "create_mqtt_simulator", return_value=components),
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
    ):
        mqtt_main.run_mqtt_simulator("XEV-041", telemetry_interval=600.0, scenario=None)

    telemetry_msgs = [
        json.loads(call.args[1])
        for call in client.publish.call_args_list
        if call.args[0] == client.telemetry_topic
    ]
    event_msgs = [
        json.loads(call.args[1])
        for call in client.publish.call_args_list
        if call.args[0] == client.charging_events_topic
    ]
    assert telemetry_msgs[0]["battery_percentage"] > 50.0
    assert event_msgs[0]["event_type"] == "charging_started"


def test_non_scenario_tick_does_not_advance_parked_vehicle():
    state = VehicleState(
        vehicle_id="XEV-042",
        battery_percentage=80.0,
        operating_state=OperatingState.PARKED,
    )
    engine = SimulationEngine(state)
    client = MagicMock(is_connected=True)
    client.telemetry_topic = "xev9s/vehicles/XEV-042/telemetry"
    client.charging_events_topic = "xev9s/vehicles/XEV-042/charging/events"
    handler = MagicMock(simulation_engine=engine)
    components = (state, VehicleStateManager(state), handler, client)

    with (
        patch.object(mqtt_main, "create_mqtt_simulator", return_value=components),
        patch.object(engine, "advance") as mock_advance,
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
    ):
        mqtt_main.run_mqtt_simulator("XEV-042", telemetry_interval=5.0, scenario=None)

    mock_advance.assert_not_called()
