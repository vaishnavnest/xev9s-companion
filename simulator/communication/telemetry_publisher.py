import json
import logging
from datetime import UTC, datetime
from typing import Any
from uuid import uuid4

from simulator.communication.mqtt_client import MQTTClient
from simulator.telemetry.outbox import TelemetryOutbox

logger = logging.getLogger(__name__)
VALID_ACK_STATUSES = frozenset({"persisted", "duplicate", "rejected"})


class TelemetryPublisher:
    """Publishes telemetry via SQLite outbox with QoS 1 and ack-based deletion."""

    def __init__(
        self,
        vehicle_id: str,
        outbox: TelemetryOutbox,
        mqtt_client: MQTTClient | None = None,
        min_retry_interval_seconds: float = 2.0,
    ) -> None:
        self.vehicle_id = vehicle_id.strip()
        self.outbox = outbox
        self.mqtt_client = mqtt_client
        self.min_retry_interval_seconds = max(0.0, float(min_retry_interval_seconds))

    def record_telemetry(self, telemetry: dict[str, Any]) -> str:
        """Assign a unique event_id and durably insert into SQLite before MQTT."""
        payload = dict(telemetry)
        raw_id = payload.get("event_id")
        event_id = (
            raw_id.strip()
            if isinstance(raw_id, str) and raw_id.strip()
            else str(uuid4())
        )
        payload["event_id"] = event_id
        self.outbox.enqueue(event_id, self.vehicle_id, payload)
        return event_id

    def flush_pending(self, max_batch: int = 20) -> int:
        """Publish pending outbox events at QoS 1, reusing the same event_id."""
        if self.mqtt_client is None:
            raise RuntimeError("MQTT client is not attached to TelemetryPublisher")
        pending = self.outbox.get_pending(self.vehicle_id, limit=max_batch)
        now = datetime.now(UTC)
        sent = 0

        for event in pending:
            if event.attempts > 0 and event.last_attempt_at is not None:
                try:
                    last_dt = datetime.fromisoformat(event.last_attempt_at)
                    if (now - last_dt).total_seconds() < self.min_retry_interval_seconds:
                        continue
                except ValueError:
                    pass
            try:
                self.mqtt_client.publish(
                    self.mqtt_client.telemetry_topic, event.payload_json, qos=1
                )
                self.outbox.record_attempt(event.event_id, attempted_at=now)
                sent += 1
            except RuntimeError:
                logger.warning(
                    "Failed to publish telemetry event %s; will retry", event.event_id
                )
                break
        return sent

    def handle_ack(self, payload: bytes) -> bool:
        """Validate backend application ack and delete matching SQLite entry."""
        try:
            data = json.loads(payload)
        except (json.JSONDecodeError, UnicodeDecodeError):
            logger.warning("Ignoring invalid JSON telemetry ack payload")
            return False

        if not isinstance(data, dict):
            logger.warning("Ignoring non-object telemetry ack payload")
            return False

        event_id = data.get("event_id")
        ack_vehicle_id = data.get("vehicle_id")
        ack_status = data.get("status")

        if (
            not isinstance(event_id, str)
            or not event_id.strip()
            or ack_vehicle_id != self.vehicle_id
            or ack_status not in VALID_ACK_STATUSES
        ):
            logger.warning("Ignoring invalid telemetry ack: %s", data)
            return False

        deleted = self.outbox.delete_acknowledged(event_id.strip(), self.vehicle_id)
        if ack_status == "rejected":
            logger.warning(
                "Telemetry event %s permanently rejected by backend (%s)",
                event_id,
                data.get("reason"),
            )
        return deleted
