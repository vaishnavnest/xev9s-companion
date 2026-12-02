import json
from collections.abc import Callable
from threading import Lock
from typing import Any

from simulator.scenarios.execution_models import (
    ConnectivityStatus,
    ScenarioExecutionUpdate,
)
from simulator.scenarios.executor import ScenarioExecutor
from simulator.scenarios.factory import create_scenario_executor
from simulator.scenarios.models import (
    RemoteOperation,
    ScenarioStatus,
    ScenarioType,
)
from simulator.telemetry.generator import TelemetryPayload, generate_telemetry
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import OperatingState, VehicleState

VALID_ACTIONS = frozenset({"select", "start", "stop", "reset"})


class ScenarioControlHandler:
    """Thread-safe runtime handler for MQTT scenario control messages."""

    def __init__(
        self,
        state: VehicleState,
        engine: SimulationEngine,
        charging_tracker: ChargingEventTracker | None = None,
        executor: ScenarioExecutor | None = None,
    ) -> None:
        self.state = state
        self.engine = engine
        self.charging_tracker = charging_tracker
        self.executor = executor
        self._lock = Lock()

    def handle_message(self, payload: bytes) -> dict[str, Any]:
        """Validate and execute a runtime scenario control message."""
        try:
            data = json.loads(payload)
        except (json.JSONDecodeError, UnicodeDecodeError):
            return {"status": "FAILED", "reason": "Invalid JSON payload"}

        if not isinstance(data, dict):
            return {"status": "FAILED", "reason": "Control payload must be a JSON object"}

        action = data.get("action")
        if not isinstance(action, str) or action.strip().lower() not in VALID_ACTIONS:
            return {"status": "FAILED", "reason": "Unsupported scenario action"}

        normalized_action = action.strip().lower()
        with self._lock:
            return self._execute_action(normalized_action, data)

    def _execute_action(self, action: str, data: dict[str, Any]) -> dict[str, Any]:
        try:
            if action == "select":
                return self._handle_select(data)
            if self.executor is None:
                return {"status": "FAILED", "action": action, "reason": "No scenario selected"}
            if action == "start":
                self.executor.start()
            elif action == "stop":
                self.executor.stop()
            elif action == "reset":
                self.executor.reset()
                if self.charging_tracker is not None:
                    self.charging_tracker.reset()
        except (TypeError, ValueError) as exc:
            return {"status": "FAILED", "action": action, "reason": str(exc)}

        return {
            "status": "SUCCESS",
            "action": action,
            "scenario": (
                self.executor.manager.selected_scenario.value
                if self.executor and self.executor.manager.selected_scenario
                else None
            ),
            "scenario_status": (
                self.executor.manager.status.value if self.executor else None
            ),
        }

    def _handle_select(self, data: dict[str, Any]) -> dict[str, Any]:
        raw_scenario = data.get("scenario")
        if not isinstance(raw_scenario, str):
            raise TypeError("A valid scenario name is required")
        scenario = ScenarioType(raw_scenario.strip().upper())

        if (
            self.executor is not None
            and self.executor.manager.status == ScenarioStatus.RUNNING
        ):
            raise ValueError("Stop the running scenario before selecting another")

        cfg = data.get("config") or {}
        if not isinstance(cfg, dict):
            raise TypeError("Scenario config must be a JSON object")

        raw_op = cfg.get("remote_operation")
        operation = (
            RemoteOperation(raw_op.strip().upper())
            if isinstance(raw_op, str)
            else None
        )
        if raw_op is not None and not isinstance(raw_op, str):
            raise ValueError("remote_operation must be a string")

        new_executor = create_scenario_executor(
            self.state,
            scenario,
            engine=self.engine,
            offline_duration_seconds=cfg.get("offline_duration_seconds", 35),
            initial_battery_percentage=cfg.get("initial_battery_percentage"),
            charging_target_percentage=cfg.get("charging_target_percentage"),
            battery_alert_threshold=cfg.get("battery_alert_threshold"),
            remote_operation=operation,
            initial_lock_state=cfg.get("initial_lock_state"),
            loop_route=cfg.get("loop_route"),
        )
        if self.charging_tracker is not None:
            self.charging_tracker.reset()
        self.executor = new_executor
        return {
            "status": "SUCCESS",
            "action": "select",
            "scenario": scenario.value,
            "scenario_status": new_executor.manager.status.value,
        }

    def stop_if_running(self) -> None:
        """Stop the active scenario safely under the controller lock."""
        with self._lock:
            if (
                self.executor is not None
                and self.executor.manager.status == ScenarioStatus.RUNNING
            ):
                self.executor.stop()

    def step(
        self,
        elapsed_seconds: float,
        telemetry_fn: Callable[[VehicleState], TelemetryPayload] = generate_telemetry,
    ) -> tuple[TelemetryPayload, ConnectivityStatus, list[dict[str, Any]]]:
        """Advance simulation state and collect telemetry and charging events."""
        with self._lock:
            connectivity = ConnectivityStatus.ONLINE
            if (
                self.executor is not None
                and self.executor.manager.status == ScenarioStatus.RUNNING
            ):
                update: ScenarioExecutionUpdate = self.executor.advance(elapsed_seconds)
                telemetry = (
                    update.telemetry
                    if telemetry_fn is generate_telemetry
                    else telemetry_fn(self.state)
                )
                connectivity = update.connectivity
            else:
                if self.executor is None and self.state.operating_state in (
                    OperatingState.DRIVING,
                    OperatingState.CHARGING,
                ):
                    self.engine.advance(elapsed_seconds)
                telemetry = telemetry_fn(self.state)

            if (
                self.executor is not None
                and self.executor.manager.status == ScenarioStatus.IDLE
            ):
                return telemetry, connectivity, []

            events = (
                self.charging_tracker.evaluate(self.state, self.engine)
                if self.charging_tracker is not None
                else []
            )
            return telemetry, connectivity, events
