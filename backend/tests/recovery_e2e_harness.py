import json
from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import MagicMock

import paho.mqtt.client as mqtt
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_state_repository import VehicleStateRepository
from backend.app.routes.auth import router as auth_router
from backend.app.routes.vehicle_states import router as vehicle_states_router
from backend.app.services.telemetry_service import TelemetryService
from bson import ObjectId
from fastapi import FastAPI
from fastapi.testclient import TestClient
from pymongo.errors import DuplicateKeyError
from simulator.communication.mqtt_handlers import handle_mqtt_command
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.vehicle.backend_client import BackendClient


class InMemoryCollection:
    """Faithful in-memory MongoDB collection supporting unique indexes and outages."""

    def __init__(self, unique_fields: tuple[str, ...] = (), partial_event_id: bool = False):
        self.docs: list[dict] = []
        self.unique_fields = unique_fields
        self.partial_event_id = partial_event_id
        self.fail_next_error: Exception | None = None

    def _maybe_fail(self) -> None:
        if self.fail_next_error is not None:
            err = self.fail_next_error
            self.fail_next_error = None
            raise err

    def _matches(self, doc: dict, query: dict) -> bool:
        for key, expected in query.items():
            actual = doc.get(key)
            if isinstance(expected, dict):
                if "$lt" in expected and not (actual < expected["$lt"]):
                    return False
            elif actual != expected:
                return False
        return True

    def find_one(self, query: dict, projection=None, sort=None):
        self._maybe_fail()
        matches = [dict(d) for d in self.docs if self._matches(d, query)]
        if not matches:
            return None
        if sort:
            field, direction = sort[0]
            matches.sort(
                key=lambda d: d.get(field) or datetime.min.replace(tzinfo=UTC),
                reverse=direction < 0,
            )
        return matches[0]

    def insert_one(self, doc: dict):
        self._maybe_fail()
        if self.unique_fields:
            for existing in self.docs:
                if self.partial_event_id and not isinstance(doc.get("event_id"), str):
                    continue
                if all(existing.get(f) == doc.get(f) for f in self.unique_fields):
                    raise DuplicateKeyError("Duplicate key")
        stored = dict(doc)
        stored.setdefault("_id", ObjectId())
        self.docs.append(stored)
        return SimpleNamespace(inserted_id=stored["_id"])

    def find_one_and_update(self, query: dict, update: dict, return_document=None):
        self._maybe_fail()
        for doc in self.docs:
            if self._matches(doc, query):
                doc.update(update.get("$set", {}))
                return dict(doc)
        return None


class InMemoryMQTTBridge:
    """Simulates MQTT v3.1.1 QoS 1 broker routing between simulator and backend."""

    def __init__(self, vehicle_id: str) -> None:
        self.vehicle_id = vehicle_id
        self.drop_next_ack = False
        self.broker_down = False
        self.backend_handler: MQTTTelemetryHandler | None = None
        self.sim_publisher: TelemetryPublisher | None = None
        self.published_telemetry: list[dict] = []
        self.ack_topic = f"xev9s/vehicles/{vehicle_id}/telemetry/ack"
        self.telemetry_topic = f"xev9s/vehicles/{vehicle_id}/telemetry"

    def sim_publish(self, topic: str, payload: str, qos: int = 1):
        if self.broker_down:
            raise RuntimeError("MQTT broker disconnected")
        if topic == self.telemetry_topic and self.backend_handler is not None:
            self.published_telemetry.append(json.loads(payload))
            msg = SimpleNamespace(topic=topic, payload=payload.encode("utf-8"))
            self.backend_handler.handle_message(msg)
        return SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)

    def backend_publish(self, topic: str, payload: str, qos: int = 1):
        if self.broker_down:
            return SimpleNamespace(rc=mqtt.MQTT_ERR_NO_CONN)
        if topic == self.ack_topic:
            if self.drop_next_ack:
                self.drop_next_ack = False
                return SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)
            if self.sim_publisher is not None:
                sim_client = SimpleNamespace(telemetry_ack_topic=self.ack_topic)
                handle_mqtt_command(
                    topic, payload.encode("utf-8"), MagicMock(), sim_client,
                    telemetry_publisher=self.sim_publisher,
                )
        return SimpleNamespace(rc=mqtt.MQTT_ERR_SUCCESS)


def build_e2e_env(monkeypatch, vehicle_id: str = "XEV9S000007"):
    """Wire FastAPI, in-memory MongoDB, MQTT bridge, and simulator BackendClient."""
    monkeypatch.setenv("SIMULATOR_AUTH_SECRET", "test-test-test-test")  # gitleaks:allow
    vehicles = InMemoryCollection(unique_fields=("vehicle_id",))
    vehicles.insert_one({"vehicle_id": vehicle_id, "is_active": True})
    user_vehicles = InMemoryCollection()
    vehicle_states = InMemoryCollection(unique_fields=("vehicle_id",))
    vehicle_telemetry = InMemoryCollection(
        unique_fields=("vehicle_id", "event_id"), partial_event_id=True
    )
    collections = {
        "vehicles": vehicles,
        "user_vehicles": user_vehicles,
        "vehicle_states": vehicle_states,
        "vehicle_telemetry": vehicle_telemetry,
    }
    db = MagicMock()
    db.__getitem__.side_effect = collections.__getitem__

    app = FastAPI()
    app.include_router(auth_router)
    app.include_router(vehicle_states_router)
    app.state.database = db
    api_client = TestClient(app)

    backend_client = BackendClient("http://testserver")

    def fake_request(method, path, payload=None, token=None):
        headers = {"Authorization": f"Bearer {token}"} if token else {}
        resp = api_client.request(method, path, json=payload, headers=headers)
        return resp.status_code, resp.json() if resp.content else {}

    monkeypatch.setattr(backend_client, "_request_json", fake_request)

    bridge = InMemoryMQTTBridge(vehicle_id)
    backend_mqtt = SimpleNamespace(publish=bridge.backend_publish)
    telemetry_service = TelemetryService(
        telemetry_repository=TelemetryRepository(vehicle_telemetry),
        vehicle_repository=VehicleRepository(vehicles, user_vehicles),
        vehicle_state_repository=VehicleStateRepository(vehicle_states),
    )
    bridge.backend_handler = MQTTTelemetryHandler(backend_mqtt, telemetry_service)
    sim_mqtt = SimpleNamespace(
        telemetry_topic=bridge.telemetry_topic,
        telemetry_ack_topic=bridge.ack_topic,
        publish=bridge.sim_publish,
    )
    return collections, backend_client, bridge, sim_mqtt
