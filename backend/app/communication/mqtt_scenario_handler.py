import json
import logging
import re

from backend.app.schemas.command import CommandRequest

logger = logging.getLogger(__name__)

SCENARIO_EVENTS_TOPIC = "xev9s/vehicles/+/scenarios/events"
SCENARIO_TOPIC_PATTERN = re.compile(
    r"^xev9s/vehicles/([A-Za-z0-9_-]+)/scenarios/events$"
)


class MQTTScenarioHandler:
    """Handle scenario lifecycle events published by the simulator."""

    def __init__(
        self,
        trip_service: object | None = None,
        charging_service: object | None = None,
        command_service: object | None = None,
        vehicle_repository: object | None = None,
        telemetry_evaluator: object | None = None,
    ) -> None:
        self.trip_service = trip_service
        self.charging_service = charging_service
        self.command_service = command_service
        self.vehicle_repository = vehicle_repository
        self.telemetry_evaluator = telemetry_evaluator

    def handle_message(self, topic: str, payload: bytes) -> None:
        """Validate topic and payload and dispatch scenario lifecycle events."""
        match = SCENARIO_TOPIC_PATTERN.fullmatch(topic)
        if match is None:
            logger.warning("Ignoring invalid scenario event topic: %s", topic)
            return

        vehicle_id = match.group(1)
        try:
            event = json.loads(payload)
        except (json.JSONDecodeError, UnicodeDecodeError):
            logger.warning("Rejected invalid scenario event payload on %s", topic)
            return

        if not isinstance(event, dict) or event.get("vehicle_id") != vehicle_id:
            logger.warning("Scenario event vehicle ID mismatch on %s", topic)
            return

        event_type = event.get("event_type")
        if event_type == "scenario_aborted":
            if self.trip_service is not None and hasattr(self.trip_service, "abort_active_trip"):
                self.trip_service.abort_active_trip(vehicle_id)
            raw_session_id = event.get("session_id")
            session_id = raw_session_id if isinstance(raw_session_id, str) else None
            if self.charging_service is not None and hasattr(self.charging_service, "cancel_active_session"):
                self.charging_service.cancel_active_session(vehicle_id, session_id=session_id)
        elif event_type == "scenario_low_battery_configured":
            self._handle_low_battery_config(vehicle_id, event.get("threshold"))
        elif event_type == "scenario_remote_op_requested":
            self._handle_remote_op(vehicle_id, event.get("operation"))

    def _handle_low_battery_config(self, vehicle_id: str, threshold: object) -> None:
        if self.telemetry_evaluator is None or not hasattr(self.telemetry_evaluator, "set_vehicle_threshold"):
            return
        value = float(threshold) if isinstance(threshold, (int, float)) and not isinstance(threshold, bool) else None
        self.telemetry_evaluator.set_vehicle_threshold(vehicle_id, value)

    def _handle_remote_op(self, vehicle_id: str, operation: object) -> None:
        if self.command_service is None or self.vehicle_repository is None or not isinstance(operation, str):
            return
        associations = getattr(self.vehicle_repository, "associations", None)
        assoc = associations.find_one({"vehicle_id": vehicle_id}) if associations is not None else None
        if not assoc or "user_id" not in assoc:
            logger.warning("No associated user found for scenario remote op on %s", vehicle_id)
            return
        try:
            req = CommandRequest(operation=operation.strip().lower())
            self.command_service.submit_command(user_id=str(assoc["user_id"]), vehicle_id=vehicle_id, request=req)
        except Exception:
            logger.warning("Scenario remote operation dispatch failed for %s", vehicle_id, exc_info=True)
