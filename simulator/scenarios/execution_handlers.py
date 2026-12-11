from collections.abc import Callable
from math import sqrt

from simulator.scenarios.execution_models import ConnectivityStatus
from simulator.scenarios.manager import ScenarioManager
from simulator.scenarios.models import ScenarioType
from simulator.scenarios.route import advance_route, calculate_distance
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import OperatingState, VehicleState
from simulator.vehicle.state_manager import VehicleStateManager


class ScenarioExecutionHandlers:
    """Handles scenario-specific vehicle simulation behaviour."""

    def __init__(
        self,
        manager: ScenarioManager,
        engine: SimulationEngine,
        state_manager: VehicleStateManager,
        emit: Callable[..., None],
    ) -> None:
        self.manager = manager
        self.engine = engine
        self.state: VehicleState = manager.state
        self.state_manager = state_manager
        self.emit = emit
        self.route_segment_index = 0
        self.starting_odometer = self.state.odometer_km

    def reset_progress(self) -> None:
        """Reset route progress after scenario reset or restart."""
        self.route_segment_index = 0
        self.starting_odometer = self.state.odometer_km

    def advance(
        self,
        scenario: ScenarioType,
        elapsed_seconds: float,
        total_elapsed: float,
        connectivity: ConnectivityStatus,
    ) -> ConnectivityStatus:
        """Execute the selected scenario's next simulation step."""
        if scenario in (
            ScenarioType.DRIVING_ROUTE,
            ScenarioType.COMPLETED_JOURNEY,
        ):
            self._advance_driving(elapsed_seconds)

        elif scenario == ScenarioType.CHARGING_TO_TARGET:
            self._advance_charging(elapsed_seconds)

        elif scenario == ScenarioType.CHARGING_INTERRUPTION:
            self.state_manager.interrupt_charging()
            self.manager.complete()
            self.emit("CHARGING_INTERRUPTED")

        elif scenario == ScenarioType.CONNECTIVITY_LOSS_RESTORE:
            connectivity = self._advance_connectivity(
                total_elapsed,
                connectivity,
            )

        return connectivity

    def _advance_driving(self, elapsed_seconds: float) -> None:
        config = self.manager.config
        route = config.route

        if config.loop_route:
            total_distance = sum(
                calculate_distance(route[index], route[index + 1])
                for index in range(len(route) - 1)
            )
            if total_distance <= 0:
                self._complete_journey()
                return

            self.engine.advance(elapsed_seconds)
            travelled = self.state.odometer_km - self.starting_odometer
            progress = advance_route(route, 0, travelled % total_distance)
            self.route_segment_index = progress.segment_index
            self.state.latitude = progress.latitude
            self.state.longitude = progress.longitude

            if self.state.operating_state != OperatingState.DRIVING:
                self.manager.complete()
                self.emit("JOURNEY_ENDED", reason="BATTERY_DEPLETED")
            return

        total_route_distance = sum(
            calculate_distance(route[index], route[index + 1])
            for index in range(len(route) - 1)
        )
        if total_route_distance <= 0:
            self._complete_journey()
            return
        max_speed = self.engine.config.driving_speed_kph
        accel_rate = max(4.0, max_speed * 0.15)
        remaining_elapsed = elapsed_seconds
        while remaining_elapsed > 1e-9:
            travelled = self.state.odometer_km - self.starting_odometer
            rem_distance = total_route_distance - travelled
            if rem_distance <= 1e-6:
                progress = advance_route(route, 0, total_route_distance)
                self.route_segment_index = progress.segment_index
                self.state.latitude = progress.latitude
                self.state.longitude = progress.longitude
                self._complete_journey()
                return
            t_accel = (
                7200.0
                * rem_distance
                / (self.state.speed_kph + sqrt(self.state.speed_kph ** 2 + 7200.0 * accel_rate * rem_distance))
            )
            safe_seconds = min(t_accel, rem_distance / max_speed * 3600.0)
            step_seconds = min(remaining_elapsed, safe_seconds)
            self.engine.advance(step_seconds)
            remaining_elapsed -= step_seconds
            travelled = self.state.odometer_km - self.starting_odometer
            progress = advance_route(route, 0, travelled)
            self.route_segment_index = progress.segment_index
            self.state.latitude = progress.latitude
            self.state.longitude = progress.longitude
            if progress.completed:
                self._complete_journey()
                return
            if self.state.operating_state != OperatingState.DRIVING:
                self.manager.complete()
                self.emit("JOURNEY_ENDED", reason="BATTERY_DEPLETED")
                return

    def _complete_journey(self) -> None:
        if self.state.operating_state == OperatingState.DRIVING:
            self.state_manager.stop_driving()

        self.manager.complete()
        self.emit("JOURNEY_COMPLETED", odometer_km=self.state.odometer_km)

    def get_charging_target(self) -> float:
        """Return the active charging target percentage."""
        return self.engine.get_effective_target(
            self.manager.config.charging_target_percentage
        )

    def _advance_charging(self, elapsed_seconds: float) -> None:
        if not self.engine.is_charging_allowed():
            self.engine.advance(elapsed_seconds)
            return

        target = self.get_charging_target()

        if self.state.battery_percentage >= target:
            self.complete_charging()
            return

        power = self.engine.config.charging_power_kw
        capacity = self.engine.config.battery_capacity_kwh
        energy_needed = (target - self.state.battery_percentage) * capacity / 100
        seconds_to_target = energy_needed / power * 3600

        self.engine.advance(min(elapsed_seconds, seconds_to_target))

        if self.state.battery_percentage >= target - 1e-9:
            self.state.battery_percentage = target
            self.complete_charging()

    def complete_charging(self) -> None:
        if self.state.operating_state == OperatingState.CHARGING:
            self.state_manager.stop_charging()

        self.manager.complete()
        self.emit(
            "CHARGING_TARGET_REACHED",
            battery_percentage=self.state.battery_percentage,
        )

    def _advance_connectivity(
        self,
        total_elapsed: float,
        connectivity: ConnectivityStatus,
    ) -> ConnectivityStatus:
        duration = self.manager.config.offline_duration_seconds

        if connectivity == ConnectivityStatus.ONLINE:
            connectivity = ConnectivityStatus.OFFLINE
            self.emit("CONNECTIVITY_LOST")

        if total_elapsed >= duration:
            connectivity = ConnectivityStatus.ONLINE
            self.manager.complete()
            self.emit("CONNECTIVITY_RESTORED")

        return connectivity
