import logging
from collections import deque
from collections.abc import Callable
from threading import Lock
from typing import Any

from simulator.communication.mqtt_client import MQTTClient
from simulator.communication.mqtt_handlers import publish_telemetry_and_events
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.telemetry.generator import generate_telemetry
from simulator.telemetry.outbox import TelemetryOutbox
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator

logger = logging.getLogger(__name__)


def _park_driving_state(state: VehicleState) -> None:
    state.operating_state = OperatingState.PARKED
    state.speed_kph = 0.0
    if state.charging_status != ChargingStatus.CHARGING:
        state.charging_power_kw = 0.0


class SimulatorShutdown:
    """Idempotent graceful shutdown coordinator for the MQTT simulator."""

    def __init__(
        self,
        state: VehicleState,
        coordinator: StateCoordinator,
        controller: ScenarioControlHandler,
        persist_fn: Callable[[], object],
        telemetry_publisher: TelemetryPublisher,
        mqtt_client: MQTTClient,
        outbox: TelemetryOutbox,
        pending_events: deque[dict[str, Any]],
        pending_scenario_events: deque[dict[str, Any]],
    ) -> None:
        self._state = state
        self._coordinator = coordinator
        self._controller = controller
        self._persist_fn = persist_fn
        self._telemetry_publisher = telemetry_publisher
        self._mqtt_client = mqtt_client
        self._outbox = outbox
        self._pending_events = pending_events
        self._pending_scenario_events = pending_scenario_events
        self._lock = Lock()
        self._done = False

    def execute(self) -> bool:
        """Stop driving, persist final state, publish final telemetry, and clean up."""
        with self._lock:
            if self._done:
                return False
            self._done = True

        stopped_running = False
        try:
            stopped_running = bool(self._controller.stop_if_running())
        except Exception:
            logger.warning("Failed to stop active scenario during shutdown", exc_info=True)

        transitioned_driving = False
        if isinstance(self._state, VehicleState) and (
            self._state.operating_state == OperatingState.DRIVING
            or self._state.speed_kph != 0.0
        ):
            try:
                self._coordinator.mutate(_park_driving_state)
                transitioned_driving = True
            except Exception:
                logger.warning("Failed to park driving state during shutdown", exc_info=True)

        try:
            self._persist_fn()
        except Exception:
            logger.warning("Failed to persist final state during shutdown", exc_info=True)

        if stopped_running or transitioned_driving:
            try:
                self._pending_scenario_events.extend(self._controller.drain_scenario_events())
            except Exception:
                logger.warning("Failed to drain scenario events during shutdown", exc_info=True)
            telemetry = (
                generate_telemetry(self._state)
                if isinstance(self._state, VehicleState)
                else None
            )
            if telemetry is not None:
                try:
                    self._telemetry_publisher.record_telemetry(telemetry)
                except Exception:
                    logger.warning("Failed to record final telemetry in outbox", exc_info=True)
            if self._mqtt_client.is_connected and telemetry is not None:
                try:
                    publish_telemetry_and_events(
                        self._mqtt_client,
                        telemetry,
                        self._pending_events,
                        self._pending_scenario_events or None,
                        self._telemetry_publisher,
                    )
                except Exception:
                    logger.warning("Failed to publish final telemetry during shutdown", exc_info=True)

        try:
            self._mqtt_client.disconnect()
        except Exception:
            logger.warning("Error disconnecting MQTT client during shutdown", exc_info=True)
        try:
            self._outbox.close()
        except Exception:
            logger.warning("Error closing telemetry outbox during shutdown", exc_info=True)
        return True
