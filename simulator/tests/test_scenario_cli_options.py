from unittest.mock import patch

import pytest

from simulator import main as simulator_main
from simulator import mqtt_cli, mqtt_main
from simulator.scenarios.models import RemoteOperation, ScenarioType
from simulator.vehicle.state import VehicleState


def test_parse_mqtt_args_defaults():
    args = mqtt_cli.parse_mqtt_args([])

    assert args.scenario is None
    assert args.initial_battery is None
    assert args.charging_target is None
    assert args.battery_threshold is None
    assert args.operation is None
    assert args.initial_lock_state is None
    assert args.loop_route is None


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("driving_route", "DRIVING_ROUTE"),
        ("Driving_Route", "DRIVING_ROUTE"),
        ("charging_to_target", "CHARGING_TO_TARGET"),
    ],
)
def test_scenario_names_are_case_insensitive(raw, expected):
    args = mqtt_cli.parse_mqtt_args(["--scenario", raw])
    assert args.scenario == expected

    main_args = simulator_main.build_parser().parse_args(["--scenario", raw])
    assert main_args.scenario == expected


def test_parse_mqtt_args_accepts_all_new_scenario_options():
    args = mqtt_cli.parse_mqtt_args(
        [
            "--scenario",
            "remote_op_success",
            "--initial-battery",
            "45.5",
            "--charging-target",
            "85",
            "--battery-threshold",
            "15",
            "--operation",
            "unlock",
            "--initial-lock-state",
            "locked",
            "--no-loop-route",
        ]
    )

    assert args.scenario == "REMOTE_OP_SUCCESS"
    assert args.initial_battery == 45.5
    assert args.charging_target == 85.0
    assert args.battery_threshold == 15.0
    assert args.operation == "UNLOCK"
    assert args.initial_lock_state is True
    assert args.loop_route is False


@pytest.mark.parametrize(
    "bad_args",
    [
        ["--initial-battery", "-1"],
        ["--initial-battery", "101"],
        ["--charging-target", "nan"],
        ["--battery-threshold", "150"],
        ["--operation", "honk"],
        ["--initial-lock-state", "maybe"],
    ],
)
def test_parse_mqtt_args_rejects_invalid_values(bad_args):
    with pytest.raises(SystemExit):
        mqtt_cli.parse_mqtt_args(bad_args)


def test_create_mqtt_simulator_and_executor_propagate_cli_options():
    state, _, _, _ = mqtt_main.create_mqtt_simulator(
        "XEV-010",
        initial_battery=42.0,
        initial_lock_state=False,
    )
    assert state.battery_percentage == 42.0
    assert state.is_locked is False

    executor = mqtt_cli.create_scenario_executor(
        VehicleState(vehicle_id="XEV-010"),
        ScenarioType.REMOTE_OP_SUCCESS,
        initial_battery_percentage=55.0,
        charging_target_percentage=90.0,
        battery_alert_threshold=18.0,
        remote_operation=RemoteOperation.LOCK,
        initial_lock_state=False,
        loop_route=False,
    )
    cfg = executor.manager.config
    assert cfg is not None
    assert cfg.initial_battery_percentage == 55.0
    assert cfg.charging_target_percentage == 90.0
    assert cfg.battery_alert_threshold == 18.0
    assert cfg.remote_operation == RemoteOperation.LOCK
    assert executor.state.is_locked is False


def test_main_passes_new_cli_options_to_run_mqtt_simulator():
    with patch.object(mqtt_main, "run_mqtt_simulator") as mock_run:
        result = mqtt_main.main(
            [
                "--scenario",
                "low_battery",
                "--initial-battery",
                "30",
                "--battery-threshold",
                "25",
                "--initial-lock-state",
                "unlocked",
            ]
        )

    assert result == 0
    mock_run.assert_called_once_with(
        "XEV-001",
        5.0,
        ScenarioType.LOW_BATTERY,
        latitude=mqtt_cli.DEFAULT_LATITUDE,
        longitude=mqtt_cli.DEFAULT_LONGITUDE,
        initial_battery_percentage=30.0,
        battery_alert_threshold=25.0,
        initial_lock_state=False,
    )
