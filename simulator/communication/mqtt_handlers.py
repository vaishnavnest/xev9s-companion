import json
import logging

from simulator.communication.message_handler import MQTTMessageHandler
from simulator.communication.mqtt_client import MQTTClient
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.scenarios.control_handler import ScenarioControlHandler
from simulator.vehicle.simulation_engine import SimulationEngine

logger = logging.getLogger(__name__)


def on_mqtt_connected(mqtt_client: MQTTClient) -> None:
    """Subscribe to command, preferences, scenario control, and telemetry ack topics."""
    mqtt_client.subscribe(mqtt_client.command_topic, qos=1)
    mqtt_client.subscribe(mqtt_client.charging_preferences_topic, qos=1)
    mqtt_client.subscribe(mqtt_client.scenario_control_topic, qos=1)
    mqtt_client.subscribe(mqtt_client.telemetry_ack_topic, qos=1)
    logger.info(
        "Listening on %s, %s, %s, and %s",
        mqtt_client.command_topic,
        mqtt_client.charging_preferences_topic,
        mqtt_client.scenario_control_topic,
        mqtt_client.telemetry_ack_topic,
    )


def handle_charging_preferences(
    payload: bytes,
    engine: SimulationEngine,
) -> None:
    """Parse and apply incoming charging preferences."""
    try:
        data = json.loads(payload)
    except (json.JSONDecodeError, UnicodeDecodeError):
        logger.warning("Ignoring invalid JSON charging preferences payload")
        return

    if not isinstance(data, dict):
        logger.warning("Ignoring non-object charging preferences payload")
        return

    try:
        engine.update_charging_preferences(data)
    except ValueError:
        logger.warning("Ignoring invalid charging preferences values")
        return

    logger.info(
        "Updated charging preferences: target=%.1f%%, stop_at_target=%s",
        engine.target_percentage,
        engine.stop_charging_at_target,
    )


def handle_mqtt_command(
    topic: str,
    payload: bytes,
    message_handler: MQTTMessageHandler,
    mqtt_client: MQTTClient,
    engine: SimulationEngine | None = None,
    scenario_control: ScenarioControlHandler | None = None,
    telemetry_publisher: TelemetryPublisher | None = None,
) -> None:
    """Execute an incoming command, ack, preferences update, or scenario control."""
    if (
        telemetry_publisher is not None
        and topic == getattr(mqtt_client, "telemetry_ack_topic", None)
    ):
        telemetry_publisher.handle_ack(payload)
        return

    if (
        engine is not None
        and topic == mqtt_client.charging_preferences_topic
    ):
        handle_charging_preferences(payload, engine)
        return

    if (
        scenario_control is not None
        and topic == getattr(mqtt_client, "scenario_control_topic", None)
    ):
        result = scenario_control.handle_message(payload)
        logger.info("Processed scenario control: %s", result)
        return

    if topic != mqtt_client.command_topic:
        logger.warning("Ignoring unexpected MQTT topic: %s", topic)
        return

    response = message_handler.handle_message(payload)

    try:
        mqtt_client.publish(
            mqtt_client.response_topic,
            json.dumps(response),
            qos=1,
        )
    except RuntimeError:
        logger.exception("Failed to publish command response")
        return

    logger.info(
        "Processed command %s with status %s",
        response.get("command_id"),
        response.get("status"),
    )


def publish_telemetry_and_events(
    mqtt_client: MQTTClient,
    telemetry: object,
    pending_events: object,
    pending_scenario_events: object | None = None,
    telemetry_publisher: TelemetryPublisher | None = None,
) -> None:
    """Publish scenario events, durable telemetry, and queued charging events."""
    while pending_scenario_events:
        event = pending_scenario_events[0]
        try:
            mqtt_client.publish(mqtt_client.scenario_events_topic, json.dumps(event), qos=1)
            pending_scenario_events.popleft()
        except RuntimeError:
            logger.warning("Failed to publish scenario event; will retry")
            break

    if telemetry_publisher is not None:
        telemetry_publisher.flush_pending()
    else:
        try:
            mqtt_client.publish(mqtt_client.telemetry_topic, json.dumps(telemetry), qos=1)
        except RuntimeError:
            logger.warning("Failed to publish telemetry; broker disconnected")

    while pending_events:
        event = pending_events[0]
        try:
            mqtt_client.publish(mqtt_client.charging_events_topic, json.dumps(event), qos=1)
            pending_events.popleft()
        except RuntimeError:
            logger.warning(
                "Failed to publish charging event %s; will retry",
                event.get("event_id"),
            )
            break
