import json
from datetime import UTC, datetime, timedelta
from types import SimpleNamespace

from backend.app.communication.mqtt_scenario_handler import MQTTScenarioHandler
from backend.app.repositories.trip_repository import TripRepository
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.trip_lifecycle import TripLifecycleManager
from backend.app.services.trip_service import TripService


class _InMemoryTripCollection:
    def __init__(self) -> None:
        self.docs: list[dict] = []

    def insert_one(self, doc: dict) -> None:
        self.docs.append(dict(doc))

    def find_one(self, query: dict) -> dict | None:
        for doc in self.docs:
            if all(doc.get(k) == v for k, v in query.items()):
                return dict(doc)
        return None

    def update_one(self, query: dict, update: dict) -> SimpleNamespace:
        for doc in self.docs:
            if doc.get("trip_id") == query.get("trip_id") and doc.get("status") == query.get("status"):
                if "$push" in update:
                    for field, val in update["$push"].items():
                        doc.setdefault(field, []).append(val)
                if "$set" in update:
                    doc.update(update["$set"])
                return SimpleNamespace(modified_count=1)
        return SimpleNamespace(modified_count=0)

    def find_one_and_update(self, query: dict, update: dict, return_document=None) -> dict | None:
        for doc in self.docs:
            if all(doc.get(k) == v for k, v in query.items()):
                doc.update(update["$set"])
                return dict(doc)
        return None

    def delete_one(self, query: dict) -> SimpleNamespace:
        for idx, doc in enumerate(self.docs):
            if all(doc.get(k) == v for k, v in query.items()):
                self.docs.pop(idx)
                return SimpleNamespace(deleted_count=1)
        return SimpleNamespace(deleted_count=0)

    def count_documents(self, query: dict) -> int:
        return sum(1 for doc in self.docs if all(doc.get(k) == v for k, v in query.items()))

    def find(self, query: dict, projection: dict | None = None):
        matched = [dict(doc) for doc in self.docs if all(doc.get(k) == v for k, v in query.items())]
        return _Cursor(matched)


class _Cursor:
    def __init__(self, docs: list[dict]) -> None:
        self._docs = docs

    def sort(self, *_args, **_kwargs):
        return self

    def skip(self, n: int):
        self._docs = self._docs[n:]
        return self

    def limit(self, n: int):
        self._docs = self._docs[:n]
        return self

    def __iter__(self):
        return iter(self._docs)


def _telemetry(ts: datetime, state: str = "driving", odo: float = 100.0) -> TelemetryPayload:
    return TelemetryPayload(
        vehicle_id="XEV-050",
        timestamp=ts,
        battery_percentage=80.0,
        estimated_range_km=300.0,
        speed_kph=60.0 if state == "driving" else 0.0,
        odometer_km=odo,
        latitude=12.9716,
        longitude=77.5946,
        operating_state=state,
        is_locked=False,
        charging_status="disconnected",
        charging_power_kw=0.0,
        cabin_preconditioning_active=False,
    )


def _build_stack():
    col = _InMemoryTripCollection()
    repo = TripRepository(col)  # type: ignore[arg-type]
    lifecycle = TripLifecycleManager(repo)
    service = TripService(repo, None, lifecycle)  # type: ignore[arg-type]
    handler = MQTTScenarioHandler(trip_service=service)
    return col, lifecycle, handler


def _abort_payload(action: str = "stop") -> bytes:
    return json.dumps({"event_type": "scenario_aborted", "vehicle_id": "XEV-050", "action": action}).encode()


def test_stop_and_reset_abort_trip_and_allow_fresh_trip():
    col, lifecycle, handler = _build_stack()
    t0 = datetime.now(UTC)

    # Start driving -> stop -> no completed trip and no active trip
    lifecycle.process_telemetry(_telemetry(t0, "driving", 100.0))
    assert len(col.docs) == 1 and col.docs[0]["status"] == "ongoing"
    handler.handle_message("xev9s/vehicles/XEV-050/scenarios/events", _abort_payload("stop"))
    lifecycle.process_telemetry(_telemetry(t0 + timedelta(seconds=5), "parked", 100.5))
    assert col.docs == []

    # Repeated abort is idempotent
    handler.handle_message("xev9s/vehicles/XEV-050/scenarios/events", _abort_payload("stop"))
    assert col.docs == []

    # Start driving -> reset -> no completed trip and no active trip
    lifecycle.process_telemetry(_telemetry(t0 + timedelta(seconds=10), "driving", 100.5))
    handler.handle_message("xev9s/vehicles/XEV-050/scenarios/events", _abort_payload("reset"))
    lifecycle.process_telemetry(_telemetry(t0 + timedelta(seconds=15), "parked", 100.5))
    assert col.docs == []

    # Subsequent driving scenario -> natural completion -> completed trip recorded
    lifecycle.process_telemetry(_telemetry(t0 + timedelta(seconds=20), "driving", 100.5))
    completed = lifecycle.process_telemetry(_telemetry(t0 + timedelta(seconds=80), "parked", 101.5))
    assert completed is not None
    assert completed["status"] == "completed"
    assert len(col.docs) == 1
    assert col.docs[0]["distance_km"] == 1.0


def test_handler_ignores_invalid_topic_or_mismatched_vehicle():
    col, lifecycle, handler = _build_stack()
    lifecycle.process_telemetry(_telemetry(datetime.now(UTC), "driving", 100.0))

    handler.handle_message("xev9s/vehicles/XEV-999/scenarios/events", _abort_payload())
    handler.handle_message("xev9s/vehicles/XEV-050/scenarios/events", b"not-json")
    assert len(col.docs) == 1 and col.docs[0]["status"] == "ongoing"


def test_graceful_shutdown_parked_telemetry_completes_trip_and_lists_via_api():
    from backend.app.routes.trips import list_vehicle_trips
    from fastapi import Request

    col = _InMemoryTripCollection()
    repo = TripRepository(col)  # type: ignore[arg-type]
    lifecycle = TripLifecycleManager(repo)
    vehicle_repo = SimpleNamespace(
        get_vehicle_by_id=lambda vid: {"vehicle_id": vid, "is_active": True},
        is_vehicle_associated_with_user=lambda _uid, _vid: True,
    )
    service = TripService(repo, vehicle_repo, lifecycle)  # type: ignore[arg-type]

    t0 = datetime.now(UTC)
    t1 = t0 + timedelta(seconds=60)
    lifecycle.process_telemetry(_telemetry(t0, "driving", 100.0))
    assert len(col.docs) == 1 and col.docs[0]["status"] == "ongoing"

    # Graceful shutdown sends parked telemetry without scenario_aborted
    completed = lifecycle.process_telemetry(
        TelemetryPayload(
            vehicle_id="XEV-050",
            timestamp=t1,
            battery_percentage=75.0,
            estimated_range_km=280.0,
            speed_kph=0.0,
            odometer_km=102.5,
            latitude=12.9816,
            longitude=77.6046,
            operating_state="parked",
            is_locked=False,
            charging_status="disconnected",
            charging_power_kw=0.0,
            cabin_preconditioning_active=False,
        )
    )
    assert completed is not None
    assert completed["status"] == "completed"
    assert len(col.docs) == 1
    assert col.docs[0]["distance_km"] == 2.5
    assert col.docs[0]["duration_seconds"] == 60
    assert col.docs[0]["energy_consumed_kwh"] is not None
    assert col.docs[0]["started_at"] == t0
    assert col.docs[0]["ended_at"] == t1

    req = Request({"type": "http", "app": SimpleNamespace(state=SimpleNamespace(trip_service=service))})
    response = list_vehicle_trips("XEV-050", req, current_user={"id": "user-1"})
    assert len(response.trips) == 1
    assert response.trips[0].status.value == "completed"
    assert response.trips[0].distance_km == 2.5
    assert response.trips[0].duration_seconds == 60
