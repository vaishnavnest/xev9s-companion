import math

from simulator.scenarios.executor import ScenarioExecutor
from simulator.scenarios.manager import ScenarioManager
from simulator.scenarios.models import (
    RemoteOperation,
    ScenarioConfig,
    ScenarioType,
)
from simulator.scenarios.route import build_route
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import VehicleState

DEFAULT_LATITUDE = 12.9716
DEFAULT_LONGITUDE = 77.5946


def validate_percentage(value: float, name: str) -> float:
    """Validate that a percentage value is a finite number between 0 and 100."""
    if (
        isinstance(value, bool)
        or not isinstance(value, (int, float))
        or not math.isfinite(value)
        or not 0 <= value <= 100
    ):
        raise ValueError(f"{name} must be between 0 and 100")
    return float(value)


def create_scenario_executor(
    state: VehicleState,
    scenario: ScenarioType,
    engine: SimulationEngine | None = None,
    offline_duration_seconds: int = 35,
    initial_battery_percentage: float | None = None,
    charging_target_percentage: float | None = None,
    battery_alert_threshold: float | None = None,
    remote_operation: RemoteOperation | None = None,
    initial_lock_state: bool | None = None,
    loop_route: bool | None = None,
    defer_remote_op: bool = False,
) -> ScenarioExecutor:
    """Prepare a scenario using the MQTT simulator's vehicle state."""
    manager = ScenarioManager(state)
    sim_engine = engine or SimulationEngine(state)

    init_bat = validate_percentage(
        state.battery_percentage
        if initial_battery_percentage is None
        else initial_battery_percentage,
        "initial_battery_percentage",
    )
    raw_target = (
        charging_target_percentage
        if charging_target_percentage is not None
        else (
            sim_engine.target_percentage
            if sim_engine.stop_charging_at_target
            else 100.0
        )
    )
    target_bat = (
        validate_percentage(raw_target, "charging_target_percentage")
        if scenario == ScenarioType.CHARGING_TO_TARGET
        or charging_target_percentage is not None
        else 80.0
    )
    threshold = validate_percentage(
        20.0 if battery_alert_threshold is None else battery_alert_threshold,
        "battery_alert_threshold",
    )
    loop = (
        scenario == ScenarioType.DRIVING_ROUTE
        if loop_route is None
        else loop_route
    )
    route = ()
    if scenario in (ScenarioType.DRIVING_ROUTE, ScenarioType.COMPLETED_JOURNEY):
        start_lat = state.latitude if state.latitude is not None else DEFAULT_LATITUDE
        start_lon = state.longitude if state.longitude is not None else DEFAULT_LONGITUDE
        route = build_route(start_lat, start_lon, loop=loop)

    config = ScenarioConfig(
        initial_battery_percentage=init_bat,
        charging_target_percentage=target_bat,
        battery_alert_threshold=threshold,
        initial_lock_state=initial_lock_state,
        remote_operation=remote_operation,
        offline_duration_seconds=(
            offline_duration_seconds
            if scenario == ScenarioType.CONNECTIVITY_LOSS_RESTORE
            else None
        ),
        route=route,
        loop_route=loop,
    )
    manager.select_scenario(scenario, config)
    return ScenarioExecutor(manager, sim_engine, defer_remote_op=defer_remote_op)
