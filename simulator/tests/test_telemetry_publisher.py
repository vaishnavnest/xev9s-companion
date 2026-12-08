import json
from unittest.mock import MagicMock

from simulator.communication.mqtt_client import MQTTClient
from simulator.communication.mqtt_handlers import handle_mqtt_command
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.telemetry.outbox import TelemetryOutbox


def test_durable_insert_before_mqtt_publish_and_puback_never_deletes(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    mqtt_client = MagicMock()
    mqtt_client.telemetry_topic = "xev9s/vehicles/XEV9S000007/telemetry"
    pub = TelemetryPublisher("XEV9S000007", outbox, mqtt_client, min_retry_interval_seconds=0.0)

    try:
        event_id = pub.record_telemetry({"vehicle_id": "XEV9S000007", "battery_percentage": 80.0})
        assert outbox.count_pending("XEV9S000007") == 1

        sent = pub.flush_pending()
        assert sent == 1
        mqtt_client.publish.assert_called_once()
        assert mqtt_client.publish.call_args.kwargs["qos"] == 1
        # PUBACK / publish completion must NOT delete from SQLite
        assert outbox.count_pending("XEV9S000007") == 1
        assert outbox.get_pending("XEV9S000007")[0].event_id == event_id
    finally:
        outbox.close()


def test_retry_reuses_same_event_id_and_replay_after_restart(tmp_path):
    db_path = tmp_path / "outbox.db"
    outbox1 = TelemetryOutbox(db_path)
    mqtt1 = MagicMock()
    mqtt1.telemetry_topic = "xev9s/vehicles/XEV9S000007/telemetry"
    mqtt1.publish.side_effect = RuntimeError("broker down")
    pub1 = TelemetryPublisher("XEV9S000007", outbox1, mqtt1, min_retry_interval_seconds=0.0)

    event_id = pub1.record_telemetry({"vehicle_id": "XEV9S000007", "battery_percentage": 79.0})
    assert pub1.flush_pending() == 0
    outbox1.close()

    # Restart simulator with a new outbox and connected MQTT client
    outbox2 = TelemetryOutbox(db_path)
    mqtt2 = MagicMock()
    mqtt2.telemetry_topic = "xev9s/vehicles/XEV9S000007/telemetry"
    pub2 = TelemetryPublisher("XEV9S000007", outbox2, mqtt2, min_retry_interval_seconds=0.0)
    try:
        assert pub2.flush_pending() == 1
        replayed = json.loads(mqtt2.publish.call_args.args[1])
        assert replayed["event_id"] == event_id
        assert outbox2.count_pending("XEV9S000007") == 1

        # Second retry before ack still reuses exact same event_id
        assert pub2.flush_pending() == 1
        retried = json.loads(mqtt2.publish.call_args.args[1])
        assert retried["event_id"] == event_id
    finally:
        outbox2.close()


def test_ack_validation_and_deletion(tmp_path):
    outbox = TelemetryOutbox(tmp_path / "outbox.db")
    mqtt_client = MagicMock()
    mqtt_client.telemetry_ack_topic = "xev9s/vehicles/XEV9S000007/telemetry/ack"
    mqtt_client.command_topic = "xev9s/vehicles/XEV9S000007/commands"
    mqtt_client.charging_preferences_topic = "xev9s/vehicles/XEV9S000007/charging/preferences"
    mqtt_client.scenario_control_topic = "xev9s/vehicles/XEV9S000007/scenarios/control"
    pub = TelemetryPublisher("XEV9S000007", outbox, mqtt_client)

    try:
        event_id = pub.record_telemetry({"vehicle_id": "XEV9S000007", "battery_percentage": 75.0})

        # Invalid acks must NOT delete
        assert pub.handle_ack(b"not-json") is False
        assert pub.handle_ack(json.dumps({"event_id": event_id, "vehicle_id": "OTHER", "status": "persisted"}).encode()) is False
        assert pub.handle_ack(json.dumps({"event_id": event_id, "vehicle_id": "XEV9S000007", "status": "unknown"}).encode()) is False
        assert outbox.count_pending("XEV9S000007") == 1

        # Valid ack routed through handle_mqtt_command deletes from SQLite
        handle_mqtt_command(
            mqtt_client.telemetry_ack_topic,
            json.dumps({"event_id": event_id, "vehicle_id": "XEV9S000007", "status": "persisted"}).encode(),
            MagicMock(),
            mqtt_client,
            telemetry_publisher=pub,
        )
        assert outbox.count_pending("XEV9S000007") == 0
    finally:
        outbox.close()


def test_mqtt_client_uses_stable_client_id_and_persistent_session(monkeypatch):
    monkeypatch.setenv("MQTT_CLIENT_ID", "xev9s-simulator-XEV9S000007")
    client = MQTTClient(vehicle_id="XEV9S000007")
    assert client.client_id == "xev9s-simulator-XEV9S000007"
    assert client.client._clean_session is False
    assert client.telemetry_ack_topic == "xev9s/vehicles/XEV9S000007/telemetry/ack"
