import json
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta

from backend.app.communication.mqtt_scenario_handler import MQTTScenarioHandler
from backend.app.repositories.charging_event_repository import ChargingEventRepository
from backend.app.repositories.charging_session_repository import (
    ChargingSessionRepository,
)
from backend.app.schemas.charging_event import ChargingEvent
from backend.app.schemas.charging_session import ChargingSessionStatus
from backend.app.services.charging_event_service import ChargingEventService


class _InMemoryCollection:
    def __init__(self, unique_field: str) -> None:
        self.docs: list[dict] = []
        self.unique_field = unique_field

    def insert_one(self, doc: dict, session=None) -> None:
        self.docs.append(dict(doc))

    def find_one(self, query: dict, projection=None, session=None) -> dict | None:
        for doc in self.docs:
            if _matches(doc, query):
                return dict(doc)
        return None

    def find_one_and_update(self, query: dict, update: dict, return_document=None, projection=None, session=None):
        for doc in self.docs:
            if _matches(doc, query):
                doc.update(update["$set"])
                return dict(doc)
        return None


def _matches(doc: dict, query: dict) -> bool:
    for key, val in query.items():
        if isinstance(val, dict) and "$in" in val:
            if doc.get(key) not in val["$in"]:
                return False
        elif doc.get(key) != val:
            return False
    return True


class _FakeMongoClient:
    @contextmanager
    def start_session(self):
        class _Session:
            @contextmanager
            def start_transaction(self):
                yield
        yield _Session()


def _build_stack():
    events_col = _InMemoryCollection("event_id")
    sessions_col = _InMemoryCollection("session_id")
    service = ChargingEventService(
        ChargingEventRepository(events_col),  # type: ignore[arg-type]
        ChargingSessionRepository(sessions_col),  # type: ignore[arg-type]
        _FakeMongoClient(),
    )
    handler = MQTTScenarioHandler(charging_service=service)
    return sessions_col, service, handler


def _charging_event(event_id: str, session_id: str, event_type: str, ts: datetime, battery: float) -> ChargingEvent:
    return ChargingEvent(
        event_id=event_id,
        vehicle_id="XEV-060",
        session_id=session_id,
        event_type=event_type,
        timestamp=ts,
        battery_percentage=battery,
        target_percentage=80.0,
        charging_power_kw=7.2 if event_type != "completed" else 0.0,
    )


def _abort_msg(action: str, session_id: str) -> bytes:
    return json.dumps({
        "event_type": "scenario_aborted",
        "vehicle_id": "XEV-060",
        "action": action,
        "session_id": session_id,
    }).encode()


def test_reset_and_stop_cancel_session_and_allow_next_run():
    col, service, handler = _build_stack()
    t0 = datetime.now(UTC)

    # Start charging -> reset -> session cancelled, not active or completed
    service.process_event(_charging_event("e1", "chg-1", "charging_started", t0, 50.0))
    assert col.docs[0]["status"] == ChargingSessionStatus.ACTIVE.value

    handler.handle_message("xev9s/vehicles/XEV-060/scenarios/events", _abort_msg("reset", "chg-1"))
    assert col.docs[0]["status"] == ChargingSessionStatus.CANCELLED.value
    assert col.docs[0]["charging_power_kw"] == 0.0

    # Repeated cleanup is safe and idempotent
    handler.handle_message("xev9s/vehicles/XEV-060/scenarios/events", _abort_msg("reset", "chg-1"))

    # Start again -> stop -> second session starts and cancels cleanly
    service.process_event(_charging_event("e2", "chg-2", "charging_started", t0 + timedelta(seconds=10), 50.0))
    handler.handle_message("xev9s/vehicles/XEV-060/scenarios/events", _abort_msg("stop", "chg-2"))
    assert col.docs[1]["status"] == ChargingSessionStatus.CANCELLED.value

    # Third run completes naturally
    service.process_event(_charging_event("e3", "chg-3", "charging_started", t0 + timedelta(seconds=20), 75.0))
    service.process_event(_charging_event("e4", "chg-3", "completed", t0 + timedelta(seconds=80), 80.0))
    assert col.docs[2]["status"] == ChargingSessionStatus.COMPLETED.value


def test_runtime_charging_interruption_persists_one_interrupted_session():
    col, service, _ = _build_stack()
    t0 = datetime.now(UTC)

    service.process_event(_charging_event("e1", "chg-int-1", "charging_started", t0, 60.0))
    service.process_event(
        ChargingEvent(
            event_id="e2",
            vehicle_id="XEV-060",
            session_id="chg-int-1",
            event_type="interrupted",
            timestamp=t0 + timedelta(seconds=5),
            battery_percentage=60.0,
            target_percentage=80.0,
            charging_power_kw=0.0,
            interruption_reason="Charging interrupted",
        )
    )

    assert len(col.docs) == 1
    assert col.docs[0]["session_id"] == "chg-int-1"
    assert col.docs[0]["status"] == ChargingSessionStatus.INTERRUPTED.value

