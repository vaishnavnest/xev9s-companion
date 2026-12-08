import json
import logging
import re
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

import paho.mqtt.client as mqtt
from backend.app.core.exceptions import (
    StateHashConflictError,
    VehicleNotActiveError,
)
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.telemetry_service import TelemetryService
from pydantic import ValidationError
from pymongo.errors import PyMongoError

logger = logging.getLogger(__name__)

TOPIC_PATTERN = re.compile(r"^xev9s/vehicles/([A-Za-z0-9_-]+)/telemetry$")
ACK_TOPIC_TEMPLATE = "xev9s/vehicles/{vehicle_id}/telemetry/ack"


class MQTTTelemetryHandler:
    """Validate, ingest, and acknowledge incoming MQTT telemetry messages."""

    def __init__(
        self,
        client: mqtt.Client,
        telemetry_service: TelemetryService,
        on_telemetry: Callable[[dict[str, Any]], None] | None = None,
    ) -> None:
        self.client = client
        self.telemetry_service = telemetry_service
        self.on_telemetry = on_telemetry

    def publish_ack(
        self,
        vehicle_id: str,
        event_id: str,
        ack_status: str,
        state_version: int | None = None,
        reason: str | None = None,
    ) -> None:
        """Publish an application-level telemetry acknowledgement at QoS 1."""
        topic = ACK_TOPIC_TEMPLATE.format(vehicle_id=vehicle_id)
        payload: dict[str, Any] = {
            "event_id": event_id,
            "vehicle_id": vehicle_id,
            "status": ack_status,
            "acknowledged_at": datetime.now(UTC).isoformat(),
        }
        if state_version is not None:
            payload["state_version"] = state_version
        if reason is not None:
            payload["reason"] = reason

        try:
            result = self.client.publish(topic, json.dumps(payload), qos=1)
            if getattr(result, "rc", mqtt.MQTT_ERR_SUCCESS) != mqtt.MQTT_ERR_SUCCESS:
                logger.warning("Failed to publish telemetry ack to %s: rc=%s", topic, result.rc)
        except Exception:
            logger.exception("Error publishing telemetry ack to %s", topic)

    def handle_message(self, message: mqtt.MQTTMessage) -> None:
        """Validate, persist idempotently, and publish application ack."""
        match = TOPIC_PATTERN.fullmatch(message.topic)
        if match is None:
            logger.warning("Ignoring invalid telemetry topic: %s", message.topic)
            return

        vehicle_id = match.group(1)
        try:
            raw_payload = json.loads(message.payload)
        except (json.JSONDecodeError, UnicodeDecodeError):
            logger.warning("Rejected invalid JSON telemetry on %s", message.topic)
            return

        if not isinstance(raw_payload, dict):
            logger.warning("Rejected non-object telemetry on %s", message.topic)
            return

        raw_event_id = raw_payload.get("event_id")
        event_id = (
            raw_event_id.strip()
            if isinstance(raw_event_id, str) and raw_event_id.strip()
            else None
        )

        try:
            telemetry = TelemetryPayload.model_validate(raw_payload)
        except ValidationError:
            logger.warning("Rejected invalid telemetry payload on %s", message.topic, exc_info=True)
            if event_id is not None:
                self.publish_ack(vehicle_id, event_id, "rejected", reason="invalid_payload")
            return

        if telemetry.vehicle_id != vehicle_id:
            logger.warning("Telemetry vehicle ID does not match topic")
            if event_id is not None:
                self.publish_ack(
                    vehicle_id, event_id, "rejected",
                    state_version=telemetry.state_version, reason="vehicle_id_mismatch",
                )
            return

        try:
            if callable(
                getattr(type(self.telemetry_service), "ingest_telemetry_event", None)
            ):
                result = self.telemetry_service.ingest_telemetry_event(telemetry)
                saved = result["telemetry"]
                is_duplicate = bool(result.get("duplicate", False))
            else:
                saved = self.telemetry_service.ingest_telemetry(telemetry)
                is_duplicate = False
        except VehicleNotActiveError:
            logger.warning("Rejected telemetry from inactive vehicle: %s", vehicle_id)
            if event_id is not None:
                self.publish_ack(
                    vehicle_id, event_id, "rejected",
                    state_version=telemetry.state_version, reason="vehicle_not_active",
                )
            return
        except StateHashConflictError:
            logger.error(
                "Permanent state conflict for vehicle %s at state_version %s",
                vehicle_id, telemetry.state_version,
            )
            if event_id is not None:
                self.publish_ack(
                    vehicle_id, event_id, "rejected",
                    state_version=telemetry.state_version, reason="state_hash_conflict",
                )
            return
        except ValueError:
            logger.warning("Rejected telemetry validation error for %s", vehicle_id, exc_info=True)
            if event_id is not None:
                self.publish_ack(
                    vehicle_id, event_id, "rejected",
                    state_version=telemetry.state_version, reason="validation_error",
                )
            return
        except PyMongoError:
            logger.exception("Temporary MongoDB failure processing telemetry for %s", vehicle_id)
            return
        except Exception:
            logger.exception("Failed to process telemetry from vehicle %s", vehicle_id)
            return

        if event_id is not None:
            ack_status = "duplicate" if is_duplicate else "persisted"
            self.publish_ack(
                vehicle_id, event_id, ack_status, state_version=telemetry.state_version
            )

        if not is_duplicate and self.on_telemetry is not None:
            try:
                self.on_telemetry(saved)
            except Exception:
                logger.exception("Failed to notify WebSocket clients")
