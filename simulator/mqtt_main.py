import logging
import math
import time
from collections import deque

from simulator.communication.message_handler import MQTTMessageHandler
from simulator.communication.mqtt_client import MQTTClient
from simulator.communication.mqtt_handlers import (
    handle_charging_preferences,
    handle_mqtt_command,
    on_mqtt_connected,
    publish_telemetry_and_events,
)
from simulator.mqtt_cli import (
    DEFAULT_LATITUDE,
    DEFAULT_LONGITUDE,
    build_run_kwargs,
    create_scenario_executor,
    parse_mqtt_args,
)
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.scenarios.execution_models import ConnectivityStatus
from simulator.scenarios.models import RemoteOperation, ScenarioType
from simulator.telemetry.generator import generate_telemetry
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_manager import VehicleStateManager
from simulator.vehicle.state_persistence import (
    hydrate_vehicle_state,
    save_persisted_state,
)

logger = logging.getLogger(__name__)

__all__ = [
    "DEFAULT_LATITUDE",
    "DEFAULT_LONGITUDE",
    "ChargingEventTracker",
    "create_mqtt_simulator",
    "create_scenario_executor",
    "handle_charging_preferences",
    "handle_mqtt_command",
    "main",
    "on_mqtt_connected",
    "run_mqtt_simulator",
]


def create_mqtt_simulator(
    vehicle_id: str,
    latitude: float = DEFAULT_LATITUDE,
    longitude: float = DEFAULT_LONGITUDE,
    engine: SimulationEngine | None = None,
    initial_battery: float = 80.0,
    initial_lock_state: bool | None = None,
    scenario_control: ScenarioControlHandler | None = None,
) -> tuple[VehicleState, VehicleStateManager, MQTTMessageHandler, MQTTClient]:
    """Create the vehicle state and its MQTT communication components."""
    state = (
        engine.state
        if engine is not None
        else VehicleState(
            vehicle_id=vehicle_id,
            battery_percentage=initial_battery,
            latitude=latitude,
            longitude=longitude,
            is_locked=True if initial_lock_state is None else initial_lock_state,
        )
    )
    state_manager = VehicleStateManager(state)
    message_handler = MQTTMessageHandler(state, state_manager)
    sim_engine = engine if engine is not None else SimulationEngine(state)

    mqtt_client = MQTTClient(
        vehicle_id=vehicle_id,
        message_callback=lambda topic, payload: handle_mqtt_command(
            topic,
            payload,
            message_handler,
            mqtt_client,
            sim_engine,
            scenario_control,
        ),
        on_connected=lambda: on_mqtt_connected(mqtt_client),
    )
    return state, state_manager, message_handler, mqtt_client


def run_mqtt_simulator(
    vehicle_id: str,
    telemetry_interval: float = 5.0,
    scenario: ScenarioType | None = None,
    latitude: float = DEFAULT_LATITUDE,
    longitude: float = DEFAULT_LONGITUDE,
    offline_duration_seconds: int = 35,
    initial_battery_percentage: float | None = None,
    charging_target_percentage: float | None = None,
    battery_alert_threshold: float | None = None,
    remote_operation: RemoteOperation | None = None,
    initial_lock_state: bool | None = None,
    loop_route: bool | None = None,
) -> None:
    """Run the simulator, process commands, and publish telemetry."""
    if not math.isfinite(telemetry_interval) or telemetry_interval <= 0:
        raise ValueError("Telemetry interval must be a positive finite number")

    charging_tracker = ChargingEventTracker()
    base_state = hydrate_vehicle_state(
        vehicle_id=vehicle_id,
        default_battery=80.0,
        default_latitude=latitude,
        default_longitude=longitude,
        initial_battery_percentage=initial_battery_percentage,
        initial_lock_state=initial_lock_state,
    )
    init_bat = base_state.battery_percentage
    engine = SimulationEngine(base_state)
    controller = ScenarioControlHandler(base_state, engine, charging_tracker)

    state, _, message_handler, mqtt_client = create_mqtt_simulator(
        vehicle_id,
        latitude=latitude,
        longitude=longitude,
        engine=engine,
        initial_battery=init_bat,
        initial_lock_state=initial_lock_state,
        scenario_control=controller,
    )
    if state is not base_state:
        maybe_engine = getattr(message_handler, "simulation_engine", None)
        engine = maybe_engine if isinstance(maybe_engine, SimulationEngine) else SimulationEngine(state)
        controller = ScenarioControlHandler(state, engine, charging_tracker)

    pending_events: deque[dict] = deque(maxlen=100)
    pending_scenario_events: deque[dict] = deque(maxlen=50)
    executor = (
        create_scenario_executor(
            state,
            scenario,
            engine=engine,
            offline_duration_seconds=offline_duration_seconds,
            initial_battery_percentage=initial_battery_percentage,
            charging_target_percentage=charging_target_percentage,
            battery_alert_threshold=battery_alert_threshold,
            remote_operation=remote_operation,
            initial_lock_state=initial_lock_state,
            loop_route=loop_route,
        )
        if scenario is not None
        else None
    )
    controller.executor = executor

    initial_update = None
    initial_published = scenario != ScenarioType.CONNECTIVITY_LOSS_RESTORE
    if executor is not None:
        initial_update = executor.start()
        pending_events.extend(charging_tracker.evaluate(state, engine))
        logger.info("Started scenario %s for vehicle %s", scenario.value, vehicle_id)

    try:
        mqtt_client.connect()
        for _ in range(20):
            if mqtt_client.is_connected:
                break
            time.sleep(0.05)
        logger.info("MQTT simulator started for vehicle %s", vehicle_id)
        while True:
            if mqtt_client.is_connected:
                if not initial_published and initial_update is not None:
                    telemetry = initial_update.telemetry
                    connectivity = initial_update.connectivity
                    initial_published = True
                else:
                    telemetry, connectivity, events = controller.step(
                        telemetry_interval,
                        telemetry_fn=generate_telemetry,
                    )
                    pending_events.extend(events)
                pending_scenario_events.extend(controller.drain_scenario_events())

                if connectivity == ConnectivityStatus.ONLINE:
                    publish_telemetry_and_events(mqtt_client, telemetry, pending_events, pending_scenario_events or None)
                save_persisted_state(state)
            time.sleep(telemetry_interval)
    except KeyboardInterrupt:
        logger.info("MQTT simulator shutdown requested")
    finally:
        controller.stop_if_running()
        save_persisted_state(state)
        mqtt_client.disconnect()
        logger.info("MQTT simulator stopped")


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and start the MQTT simulator."""
    args = parse_mqtt_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    scenario = ScenarioType(args.scenario) if args.scenario else None
    run_mqtt_simulator(args.vehicle_id, args.telemetry_interval, scenario, **build_run_kwargs(args, scenario))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
