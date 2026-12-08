import logging
import os
from collections.abc import Callable
from typing import Any
from uuid import uuid4

import paho.mqtt.client as mqtt
from backend.app.communication.mqtt_charging_handler import (
    CHARGING_EVENTS_TOPIC,
    MQTTChargingHandler,
)
from backend.app.communication.mqtt_command_handler import MQTTCommandHandler
from backend.app.communication.mqtt_scenario_handler import (
    SCENARIO_EVENTS_TOPIC,
    MQTTScenarioHandler,
)
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.core.exceptions import MQTTUnavailableError
from backend.app.schemas.telemetry import TelemetryPayload  # noqa: F401
from backend.app.services.telemetry_service import TelemetryService
from dotenv import load_dotenv

load_dotenv()

logger = logging.getLogger(__name__)
TELEMETRY_TOPIC = "xev9s/vehicles/+/telemetry"


class MQTTSubscriber:
    """Receive telemetry, charging events, and command responses."""

    def __init__(
        self,
        telemetry_service: TelemetryService,
        on_connect_callback: Callable[[], None] | None = None,
        on_telemetry: Callable[[dict[str, Any]], None] | None = None,
        charging_handler: MQTTChargingHandler | None = None,
        scenario_handler: MQTTScenarioHandler | None = None,
    ) -> None:
        self.telemetry_service = telemetry_service
        self.on_connect_callback = on_connect_callback
        self.on_telemetry = on_telemetry
        self.charging_handler = charging_handler
        self.scenario_handler = scenario_handler
        self.command_handler: MQTTCommandHandler | None = None
        self.host = os.getenv("MQTT_BROKER_HOST", "127.0.0.1")
        self.port = int(os.getenv("MQTT_BROKER_PORT", "1884"))
        self.keepalive = int(os.getenv("MQTT_KEEPALIVE", "60"))

        if not self.host.strip():
            raise ValueError("MQTT broker host cannot be empty")
        if not 1 <= self.port <= 65535:
            raise ValueError("MQTT broker port must be between 1 and 65535")
        if self.keepalive <= 0:
            raise ValueError("MQTT keepalive must be positive")

        self._connected = False
        client_id = (
            os.getenv("MQTT_CLIENT_ID", "").strip()
            or f"xev9s-backend-telemetry-{uuid4().hex[:8]}"
        )
        self.client = mqtt.Client(
            callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
            client_id=client_id,
            clean_session=False,
            protocol=mqtt.MQTTv311,
        )
        self.client.reconnect_delay_set(min_delay=1, max_delay=30)
        self.client.on_connect = self._on_connect
        self.client.on_disconnect = self._on_disconnect
        self.client.on_message = self._on_message
        self.telemetry_handler = MQTTTelemetryHandler(
            self.client, telemetry_service, on_telemetry=on_telemetry
        )

    @property
    def is_connected(self) -> bool:
        """Return whether the subscriber is connected and subscribed."""
        return self._connected

    def _on_connect(
        self,
        client: mqtt.Client,
        userdata: object,
        flags: mqtt.ConnectFlags,
        reason_code: mqtt.ReasonCode,
        properties: mqtt.Properties | None,
    ) -> None:
        """Subscribe to telemetry, charging, scenario, and response topics."""
        self._connected = False
        if reason_code.is_failure:
            logger.error("MQTT connection rejected: %s", reason_code)
            return

        subscriptions = (
            (TELEMETRY_TOPIC, 1),
            (CHARGING_EVENTS_TOPIC, 1),
            (SCENARIO_EVENTS_TOPIC, 0),
        )
        for topic, qos in subscriptions:
            result, _ = client.subscribe(topic, qos=qos)
            if result != mqtt.MQTT_ERR_SUCCESS:
                logger.error("Failed to subscribe to %s", topic)
                return
            logger.info("Subscribed to %s (qos=%s)", topic, qos)

        if self.command_handler is not None:
            try:
                self.command_handler.subscribe_responses()
            except MQTTUnavailableError:
                logger.exception("Failed to subscribe to command responses")
                return

        self._connected = True
        if self.on_connect_callback is not None:
            try:
                self.on_connect_callback()
            except Exception:
                logger.exception("MQTT connection callback failed")

    def _on_disconnect(
        self,
        client: mqtt.Client,
        userdata: object,
        disconnect_flags: mqtt.DisconnectFlags,
        reason_code: mqtt.ReasonCode,
        properties: mqtt.Properties | None,
    ) -> None:
        """Update connection state after disconnection."""
        self._connected = False
        logger.info("MQTT subscriber disconnected: %s", reason_code)

    def _on_message(
        self,
        client: mqtt.Client,
        userdata: object,
        message: mqtt.MQTTMessage,
    ) -> None:
        """Route messages to their respective handlers."""
        if message.topic.endswith("/responses"):
            if self.command_handler is not None:
                self.command_handler.handle_response(message.topic, message.payload)
        elif message.topic.endswith("/charging/events"):
            if self.charging_handler is not None:
                self.charging_handler.handle_message(message.topic, message.payload)
        elif message.topic.endswith("/scenarios/events"):
            if self.scenario_handler is not None:
                self.scenario_handler.handle_message(message.topic, message.payload)
        else:
            self._handle_telemetry(message)

    def _handle_telemetry(self, message: mqtt.MQTTMessage) -> None:
        """Delegate telemetry validation, persistence, and ack publishing."""
        self.telemetry_handler.on_telemetry = self.on_telemetry
        self.telemetry_handler.handle_message(message)

    def start(self) -> None:
        """Connect to the broker and start its network loop."""
        if self.client.is_connected():
            return
        try:
            self.client.connect(self.host, self.port, self.keepalive)
        except OSError as exc:
            logger.warning(
                "MQTT broker unavailable at %s:%s (%s); retrying in background",
                self.host,
                self.port,
                exc,
            )
            self.client.connect_async(self.host, self.port, self.keepalive)
        self.client.loop_start()

    def stop(self) -> None:
        """Disconnect from the broker and stop its network loop."""
        if self.client.is_connected():
            self.client.disconnect()
        self.client.loop_stop()
        self._connected = False
