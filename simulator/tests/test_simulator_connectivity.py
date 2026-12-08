import json
from unittest.mock import MagicMock, patch

from simulator import mqtt_main
from simulator.mqtt_cli import create_scenario_executor, parse_mqtt_args
from simulator.scenarios.models import ScenarioType
from simulator.vehicle.state import VehicleState


def test_cli_parses_offline_duration_and_configures_scenario():
    args = parse_mqtt_args(
        [
            "--vehicle-id",
            "XEV9S-001",
            "--scenario",
            "CONNECTIVITY_LOSS_RESTORE",
            "--offline-duration",
            "40",
        ]
    )
    assert args.offline_duration == 40

    executor = create_scenario_executor(
        VehicleState(vehicle_id="XEV9S-001"),
        ScenarioType.CONNECTIVITY_LOSS_RESTORE,
        offline_duration_seconds=args.offline_duration,
    )
    assert executor.manager.config.offline_duration_seconds == 40


def test_simulator_publishes_initial_online_stops_during_offline_and_resumes():
    state = VehicleState(vehicle_id="XEV9S-001")
    state_manager = MagicMock()
    message_handler = MagicMock()
    mqtt_client = MagicMock()
    mqtt_client.is_connected = True
    mqtt_client.telemetry_topic = "vehicles/XEV9S-001/telemetry"
    mqtt_client.charging_events_topic = "vehicles/XEV9S-001/charging-events"

    sleep_calls = 0

    def fake_sleep(_seconds):
        nonlocal sleep_calls
        sleep_calls += 1
        if sleep_calls >= 5:
            raise KeyboardInterrupt

    with (
        patch(
            "simulator.mqtt_main.create_mqtt_simulator",
            return_value=(state, state_manager, message_handler, mqtt_client),
        ),
        patch("simulator.mqtt_main.time.sleep", side_effect=fake_sleep),
    ):
        mqtt_main.run_mqtt_simulator(
            vehicle_id="XEV9S-001",
            telemetry_interval=10.0,
            scenario=ScenarioType.CONNECTIVITY_LOSS_RESTORE,
            offline_duration_seconds=25,
        )

    # Tick 1: initial Online telemetry published.
    # Tick 2-3: Offline (buffered in SQLite outbox, no publish).
    # Tick 4 (t=30 >= 25): Restored Online (replays buffered + publishes current).
    # Tick 5 (t=40, COMPLETED): Online (published).
    telemetry_publishes = [
        call
        for call in mqtt_client.publish.call_args_list
        if call.args[0] == mqtt_client.telemetry_topic
    ]
    assert len(telemetry_publishes) == 5
    first_payload = json.loads(telemetry_publishes[0].args[1])
    assert first_payload["vehicle_id"] == "XEV9S-001"
