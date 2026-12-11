import logging
import math
import os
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
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.logging_config import configure_simulator_logging
from simulator.metrics import (
    SIMULATOR_TELEMETRY_GENERATED_TOTAL,
    start_simulator_metrics_server,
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
from simulator.telemetry.outbox import TelemetryOutbox, get_outbox_db_path
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.shutdown import SimulatorShutdown
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.startup_restorer import (
    build_backend_client_from_env,
    persist_state_snapshot,
    restore_and_normalize_state,
)
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator
from simulator.vehicle.state_manager import VehicleStateManager

logger = logging.getLogger(__name__)

__all__ = [
    "DEFAULT_LATITUDE", "DEFAULT_LONGITUDE", "ChargingEventTracker",
    "create_mqtt_simulator", "create_scenario_executor", "handle_charging_preferences",
    "handle_mqtt_command", "main", "on_mqtt_connected", "run_mqtt_simulator",
]


def create_mqtt_simulator(
    vehicle_id: str,
    latitude: float = DEFAULT_LATITUDE,
    longitude: float = DEFAULT_LONGITUDE,
    engine: SimulationEngine | None = None,
    initial_battery: float = 80.0,
    initial_lock_state: bool | None = None,
    scenario_control: ScenarioControlHandler | None = None,
    coordinator: StateCoordinator | None = None,
    on_state_mutated: object | None = None,
    telemetry_publisher: TelemetryPublisher | None = None,
) -> tuple[VehicleState, VehicleStateManager, MQTTMessageHandler, MQTTClient]:
    """Create the vehicle state and its MQTT communication components."""
    state = (
        engine.state
        if engine is not None
        else VehicleState(
            vehicle_id=vehicle_id, battery_percentage=initial_battery,
            latitude=latitude, longitude=longitude,
            is_locked=True if initial_lock_state is None else initial_lock_state,
        )
    )
    state_manager = VehicleStateManager(state, coordinator=coordinator)
    mutate_cb = on_state_mutated if callable(on_state_mutated) else None
    message_handler = MQTTMessageHandler(
        state, state_manager, coordinator=coordinator, on_state_mutated=mutate_cb
    )
    sim_engine = engine if engine is not None else SimulationEngine(state, coordinator=coordinator)
    stable_client_id = os.getenv("MQTT_CLIENT_ID", "").strip() or f"xev9s-simulator-{vehicle_id}"
    mqtt_client = MQTTClient(
        vehicle_id=vehicle_id, client_id=stable_client_id,
        message_callback=lambda topic, payload: handle_mqtt_command(
            topic, payload, message_handler, mqtt_client, sim_engine, scenario_control, telemetry_publisher,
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

    backend_client, secret = build_backend_client_from_env()
    base_state, coordinator, token = restore_and_normalize_state(
        vehicle_id=vehicle_id, backend_client=backend_client, simulator_secret=secret,
        default_battery=80.0, default_latitude=latitude, default_longitude=longitude,
        initial_battery_percentage=initial_battery_percentage,
        initial_lock_state=initial_lock_state,
    )
    charging_tracker = ChargingEventTracker()
    engine = SimulationEngine(base_state, coordinator=coordinator)
    controller = ScenarioControlHandler(base_state, engine, charging_tracker, coordinator=coordinator)

    def _persist() -> None: persist_state_snapshot(coordinator, backend_client, token)

    outbox = TelemetryOutbox(get_outbox_db_path(vehicle_id))
    telemetry_publisher = TelemetryPublisher(vehicle_id, outbox)
    state, _, message_handler, mqtt_client = create_mqtt_simulator(
        vehicle_id, latitude=latitude, longitude=longitude, engine=engine,
        initial_battery=base_state.battery_percentage, initial_lock_state=initial_lock_state,
        scenario_control=controller, coordinator=coordinator, on_state_mutated=_persist,
        telemetry_publisher=telemetry_publisher,
    )
    telemetry_publisher.mqtt_client = mqtt_client
    if state is not base_state:
        maybe_engine = getattr(message_handler, "simulation_engine", None)
        engine = maybe_engine if isinstance(maybe_engine, SimulationEngine) else SimulationEngine(state, coordinator=coordinator)
        coordinator = StateCoordinator(state)
        controller = ScenarioControlHandler(state, engine, charging_tracker, coordinator=coordinator)

    pending_events: deque[dict] = deque(maxlen=100)
    pending_scenario_events: deque[dict] = deque(maxlen=50)
    executor = (
        create_scenario_executor(
            state, scenario, engine=engine, offline_duration_seconds=offline_duration_seconds,
            initial_battery_percentage=initial_battery_percentage, charging_target_percentage=charging_target_percentage,
            battery_alert_threshold=battery_alert_threshold, remote_operation=remote_operation,
            initial_lock_state=initial_lock_state, loop_route=loop_route,
        ) if scenario is not None else None
    )
    controller.executor = executor
    initial_update = None
    initial_published = scenario != ScenarioType.CONNECTIVITY_LOSS_RESTORE
    if executor is not None:
        initial_update = executor.start()
        pending_events.extend(charging_tracker.evaluate(state, engine))
        logger.info("Started scenario %s for vehicle %s", scenario.value, vehicle_id)

    shutdown = SimulatorShutdown(
        state, coordinator, controller, _persist, telemetry_publisher,
        mqtt_client, outbox, pending_events, pending_scenario_events,
    )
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
                    telemetry, connectivity = initial_update.telemetry, initial_update.connectivity
                    initial_published = True
                else:
                    telemetry, connectivity, events = controller.step(telemetry_interval, telemetry_fn=generate_telemetry)
                    pending_events.extend(events)
                pending_scenario_events.extend(controller.drain_scenario_events())
                telemetry_publisher.record_telemetry(telemetry)
                SIMULATOR_TELEMETRY_GENERATED_TOTAL.inc()
                if connectivity == ConnectivityStatus.ONLINE:
                    publish_telemetry_and_events(mqtt_client, telemetry, pending_events, pending_scenario_events or None, telemetry_publisher)
                _persist()
            time.sleep(telemetry_interval)
    except KeyboardInterrupt:
        logger.info("MQTT simulator shutdown requested")
    finally:
        shutdown.execute()
        logger.info("MQTT simulator stopped")


def main(argv: list[str] | None = None) -> int:
    """Parse arguments and start the MQTT simulator."""
    args = parse_mqtt_args(argv)
    configure_simulator_logging()
    start_simulator_metrics_server()
    scenario = ScenarioType(args.scenario) if args.scenario else None
    run_mqtt_simulator(args.vehicle_id, args.telemetry_interval, scenario, **build_run_kwargs(args, scenario))
    return 0


if __name__ == "__main__": raise SystemExit(main())
