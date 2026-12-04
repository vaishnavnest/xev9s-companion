import json
from unittest.mock import MagicMock, patch

from simulator import mqtt_main
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.manager import ScenarioManager
from simulator.scenarios.models import ScenarioConfig, ScenarioType
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_persistence import (
    hydrate_vehicle_state,
    load_persisted_state,
    save_persisted_state,
)


def test_state_persistence_roundtrip_and_cli_overrides(tmp_path):
    state = VehicleState(
        vehicle_id="XEV-PERSIST",
        battery_percentage=23.5,
        estimated_range_km=88.1,
        odometer_km=142.75,
        is_locked=False,
    )
    save_persisted_state(state, state_dir=tmp_path)

    loaded = load_persisted_state("XEV-PERSIST", state_dir=tmp_path)
    assert loaded is not None
    assert loaded["battery_percentage"] == 23.5
    assert loaded["odometer_km"] == 142.75
    assert loaded["is_locked"] is False

    # Default hydration restores persisted battery, odometer, and lock state
    hydrated = hydrate_vehicle_state("XEV-PERSIST", state_dir=tmp_path)
    assert hydrated.battery_percentage == 23.5
    assert hydrated.odometer_km == 142.75
    assert hydrated.is_locked is False

    # Explicit CLI overrides override battery/lock while preserving odometer
    overridden = hydrate_vehicle_state(
        "XEV-PERSIST",
        initial_battery_percentage=90.0,
        initial_lock_state=True,
        state_dir=tmp_path,
    )
    assert overridden.battery_percentage == 90.0
    assert overridden.is_locked is True
    assert overridden.odometer_km == 142.75


def test_completed_journey_preserves_lock_state_and_monotonic_odometer():
    state = VehicleState(vehicle_id="XEV-001", odometer_km=55.5, is_locked=True)
    manager = ScenarioManager(state)

    manager.select_scenario(ScenarioType.COMPLETED_JOURNEY)
    assert manager.state.is_locked is True
    assert manager.state.odometer_km == 55.5

    # Driving advances odometer; switching scenarios never resets it backwards
    manager.state.odometer_km = 72.3
    manager.select_scenario(ScenarioType.CHARGING_TO_TARGET)
    assert manager.state.odometer_km == 72.3
    assert manager.state.is_locked is True

    # Explicit initial_lock_state still overrides
    manager.select_scenario(
        ScenarioType.COMPLETED_JOURNEY,
        ScenarioConfig(initial_lock_state=False),
    )
    assert manager.state.is_locked is False


def test_run_mqtt_simulator_persists_and_rehydrates_state():
    client = MagicMock()
    client.is_connected = True
    client.telemetry_topic = "xev9s/vehicles/XEV-CONT/telemetry"

    # First run with explicit 24% battery and unlocked state
    with (
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
        patch.object(mqtt_main, "MQTTClient", return_value=client),
    ):
        mqtt_main.run_mqtt_simulator(
            "XEV-CONT",
            initial_battery_percentage=24.0,
            initial_lock_state=False,
        )

    # Second run without explicit battery/lock hydrates from persisted state
    client2 = MagicMock()
    client2.is_connected = True
    client2.telemetry_topic = "xev9s/vehicles/XEV-CONT/telemetry"
    with (
        patch.object(mqtt_main.time, "sleep", side_effect=KeyboardInterrupt),
        patch.object(mqtt_main, "MQTTClient", return_value=client2),
    ):
        mqtt_main.run_mqtt_simulator("XEV-CONT")

    published = json.loads(client2.publish.call_args.args[1])
    assert published["battery_percentage"] == 24.0
    assert published["is_locked"] is False


def test_charging_to_target_at_target_emits_started_and_completed():
    state = VehicleState(vehicle_id="XEV-061", battery_percentage=79.0)
    engine = SimulationEngine(state)
    engine.update_charging_preferences({"target_percentage": 80.0, "stop_charging_at_target": True})
    tracker = ChargingEventTracker()
    controller = ScenarioControlHandler(state, engine, tracker)

    controller.handle_message(
        json.dumps(
            {
                "action": "select",
                "scenario": ScenarioType.CHARGING_TO_TARGET.value,
                "config": {
                    "initial_battery_percentage": 79.0,
                    "charging_target_percentage": 80.0,
                },
            }
        ).encode()
    )
    controller.handle_message(b'{"action": "start"}')
    _, _, events1 = controller.step(60.0)
    _, _, events2 = controller.step(600.0)
    assert [e["event_type"] for e in events1] == ["charging_started"]
    assert [e["event_type"] for e in events2] == ["completed"]
