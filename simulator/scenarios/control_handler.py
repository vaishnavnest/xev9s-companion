import json
from collections import deque
from collections.abc import Callable
from datetime import UTC, datetime
from threading import RLock
from typing import TYPE_CHECKING, Any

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

if TYPE_CHECKING:
    from simulator.vehicle.state_coordinator import StateCoordinator

VALID_ACTIONS = frozenset({"select", "start", "stop", "reset"})


class ScenarioControlHandler:
    """Thread-safe runtime handler for MQTT scenario control messages."""

    def __init__(
        self,
        state: VehicleState,
        engine: SimulationEngine,
        charging_tracker: ChargingEventTracker | None = None,
        executor: ScenarioExecutor | None = None,
        coordinator: "StateCoordinator | None" = None,
    ) -> None:
        self.state = state
        self.engine = engine
        self.charging_tracker = charging_tracker
        self.executor = executor
        self._lock = coordinator.lock if coordinator is not None else RLock()
        self._scenario_events: deque[dict[str, Any]] = deque(maxlen=50)
        self._pending_charging_events: list[dict[str, Any]] = []

    def drain_scenario_events(self) -> list[dict[str, Any]]:
        """Drain and return queued scenario lifecycle events."""
        with self._lock:
            events = list(self._scenario_events)
            self._scenario_events.clear()
            return events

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
                scenario = self.executor.manager.selected_scenario
                cfg = self.executor.manager.config
                at_target = scenario == ScenarioType.CHARGING_TO_TARGET and self.state.battery_percentage >= self.engine.get_effective_target(cfg.charging_target_percentage if cfg else None)
                if self.charging_tracker is not None and (scenario == ScenarioType.CHARGING_INTERRUPTION or at_target):
                    self._pending_charging_events.extend(self.charging_tracker.evaluate(self.state, self.engine))
                elif scenario in (ScenarioType.REMOTE_OP_SUCCESS, ScenarioType.REMOTE_OP_FAILURE):
                    cfg = self.executor.manager.config
                    op = cfg.remote_operation if cfg and cfg.remote_operation else (RemoteOperation.UNLOCK if scenario == ScenarioType.REMOTE_OP_SUCCESS else RemoteOperation.LOCK)
                    self._queue_event("scenario_remote_op_requested", operation=op.value, scenario=scenario.value)
            elif action in ("stop", "reset"):
                was_running = self.executor.manager.status == ScenarioStatus.RUNNING
                session_id = self.charging_tracker.active_session_id if self.charging_tracker else None
                self.executor.stop() if action == "stop" else self.executor.reset()
                self._pending_charging_events.clear()
                if self.charging_tracker is not None:
                    self.charging_tracker.reset()
                if was_running:
                    self._queue_abort_event(action, session_id)
        except (TypeError, ValueError) as exc:
            return {"status": "FAILED", "action": action, "reason": str(exc)}

        return {"status": "SUCCESS", "action": action, "scenario": self.executor.manager.selected_scenario.value if self.executor and self.executor.manager.selected_scenario else None, "scenario_status": self.executor.manager.status.value if self.executor else None}

    def _queue_event(self, event_type: str, **extra: Any) -> None:
        self._scenario_events.append({
            "event_type": event_type,
            "vehicle_id": self.state.vehicle_id,
            "timestamp": datetime.now(UTC).isoformat(),
            **extra,
        })

    def _queue_abort_event(self, action: str, session_id: str | None = None, emit_driving: bool = True) -> None:
        scenario = self.executor.manager.selected_scenario if self.executor else None
        charging = (ScenarioType.CHARGING_TO_TARGET, ScenarioType.CHARGING_INTERRUPTION)
        driving = (ScenarioType.DRIVING_ROUTE, ScenarioType.COMPLETED_JOURNEY)
        if scenario in charging or (emit_driving and scenario in driving):
            extra: dict[str, Any] = {"scenario": scenario.value, "action": action}
            if session_id is not None:
                extra["session_id"] = session_id
            self._queue_event("scenario_aborted", **extra)

    def _handle_select(self, data: dict[str, Any]) -> dict[str, Any]:
        raw_scenario = data.get("scenario")
        if not isinstance(raw_scenario, str):
            raise TypeError("A valid scenario name is required")
        scenario = ScenarioType(raw_scenario.strip().upper())

        if self.executor is not None and self.executor.manager.status == ScenarioStatus.RUNNING:
            raise ValueError("Stop the running scenario before selecting another")

        cfg = data.get("config") or {}
        if not isinstance(cfg, dict):
            raise TypeError("Scenario config must be a JSON object")

        raw_op = cfg.get("remote_operation")
        if raw_op is not None and not isinstance(raw_op, str):
            raise ValueError("remote_operation must be a string")
        operation = RemoteOperation(raw_op.strip().upper()) if isinstance(raw_op, str) else None

        prev_scenario = self.executor.manager.selected_scenario if self.executor else None
        new_executor = create_scenario_executor(
            self.state, scenario, engine=self.engine,
            offline_duration_seconds=cfg.get("offline_duration_seconds", 35),
            initial_battery_percentage=cfg.get("initial_battery_percentage"),
            charging_target_percentage=cfg.get("charging_target_percentage"),
            battery_alert_threshold=cfg.get("battery_alert_threshold"),
            remote_operation=operation, initial_lock_state=cfg.get("initial_lock_state"),
            loop_route=cfg.get("loop_route"), defer_remote_op=True,
        )
        self._pending_charging_events.clear()
        if self.charging_tracker is not None:
            self.charging_tracker.reset()
        self.executor = new_executor
        if scenario == ScenarioType.LOW_BATTERY:
            threshold = new_executor.manager.config.battery_alert_threshold if new_executor.manager.config else None
            self._queue_event("scenario_low_battery_configured", threshold=threshold)
        elif prev_scenario == ScenarioType.LOW_BATTERY:
            self._queue_event("scenario_low_battery_configured", threshold=None)
        return {"status": "SUCCESS", "action": "select", "scenario": scenario.value, "scenario_status": new_executor.manager.status.value}

    def stop_if_running(self, emit_driving_abort: bool = True) -> bool:
        """Stop the active scenario safely under the controller lock."""
        with self._lock:
            if self.executor is None or self.executor.manager.status != ScenarioStatus.RUNNING:
                return False
            session_id = self.charging_tracker.active_session_id if self.charging_tracker else None
            self.executor.stop()
            if self.charging_tracker is not None:
                self.charging_tracker.reset()
            self._queue_abort_event("stop", session_id, emit_driving=emit_driving_abort)
            return True

    def step(
        self,
        elapsed_seconds: float,
        telemetry_fn: Callable[[VehicleState], TelemetryPayload] = generate_telemetry,
    ) -> tuple[TelemetryPayload, ConnectivityStatus, list[dict[str, Any]]]:
        """Advance simulation state and collect telemetry and charging events."""
        with self._lock:
            connectivity = ConnectivityStatus.ONLINE
            if self.executor is not None and self.executor.manager.status == ScenarioStatus.RUNNING:
                update: ScenarioExecutionUpdate = self.executor.advance(elapsed_seconds)
                telemetry = update.telemetry if telemetry_fn is generate_telemetry else telemetry_fn(self.state)
                connectivity = update.connectivity
            else:
                if self.executor is None and self.state.operating_state in (OperatingState.DRIVING, OperatingState.CHARGING):
                    self.engine.advance(elapsed_seconds)
                telemetry = telemetry_fn(self.state)

            if self.executor is not None and self.executor.manager.status == ScenarioStatus.IDLE:
                return telemetry, connectivity, []

            events = list(self._pending_charging_events)
            self._pending_charging_events.clear()
            if self.charging_tracker is not None:
                events.extend(self.charging_tracker.evaluate(self.state, self.engine))
            return telemetry, connectivity, events
