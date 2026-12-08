import json
import sqlite3
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import MagicMock

import pytest
from backend.app.communication.mqtt_telemetry_handler import MQTTTelemetryHandler
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_state_repository import VehicleStateRepository
from backend.app.services.telemetry_service import TelemetryService
from backend.tests.recovery_e2e_harness import build_e2e_env
from pymongo.errors import PyMongoError
from simulator.communication.telemetry_publisher import TelemetryPublisher
from simulator.telemetry.generator import generate_telemetry
from simulator.telemetry.outbox import OutboxStorageError, TelemetryOutbox
from simulator.vehicle.backend_client import VehicleInactiveError
from simulator.vehicle.startup_restorer import (
    persist_state_snapshot,
    restore_and_normalize_state,
)
from simulator.vehicle.state import OperatingState, VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator
from simulator.vehicle.state_manager import VehicleStateManager


def test_e2e_normal_restart_crashes_lost_ack_outages_and_recovery(monkeypatch, tmp_path):
    cols, backend_client, bridge, sim_mqtt = build_e2e_env(monkeypatch)
    state_dir, db_path = tmp_path / "state", tmp_path / "outbox.db"

    state, coord, token = restore_and_normalize_state(
        "XEV9S000007", backend_client=backend_client,
        simulator_secret="test-test-test-test", state_dir=state_dir,  # gitleaks:allow
    )
    outbox = TelemetryOutbox(db_path)
    pub = TelemetryPublisher("XEV9S000007", outbox, sim_mqtt, min_retry_interval_seconds=0.0)
    bridge.sim_publisher = pub

    mgr = VehicleStateManager(state, coordinator=coord)
    mgr.unlock_vehicle()
    pub.record_telemetry(generate_telemetry(state))
    assert pub.flush_pending() == 1
    assert outbox.count_pending("XEV9S000007") == 0
    assert len(cols["vehicle_telemetry"].docs) == 1
    assert cols["vehicle_states"].docs[0]["is_locked"] is False

    mgr.start_driving()
    state.battery_percentage = 77.5
    coord.bump_version()
    persist_state_snapshot(coord, backend_client, token, state_dir=state_dir)
    evt_crash_before = pub.record_telemetry(generate_telemetry(state))
    outbox.close()

    state2, _, _ = restore_and_normalize_state(
        "XEV9S000007", backend_client=backend_client,
        simulator_secret="test-test-test-test", state_dir=state_dir,  # gitleaks:allow
    )
    assert state2.operating_state == OperatingState.PARKED
    assert state2.battery_percentage == 77.5
    outbox2 = TelemetryOutbox(db_path)
    pub2 = TelemetryPublisher("XEV9S000007", outbox2, sim_mqtt, min_retry_interval_seconds=0.0)
    bridge.sim_publisher = pub2
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 0
    assert any(d.get("event_id") == evt_crash_before for d in cols["vehicle_telemetry"].docs)

    bridge.drop_next_ack = True
    pub2.record_telemetry(generate_telemetry(state2))
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 1
    count_before_retry = len(cols["vehicle_telemetry"].docs)
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 0
    assert len(cols["vehicle_telemetry"].docs) == count_before_retry

    cols["vehicle_telemetry"].fail_next_error = PyMongoError("temporary outage")
    pub2.record_telemetry(generate_telemetry(state2))
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 1
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 0

    bridge.broker_down = True
    pub2.record_telemetry(generate_telemetry(state2))
    assert pub2.flush_pending() == 0
    assert outbox2.count_pending("XEV9S000007") == 1
    bridge.broker_down = False
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 0

    bridge.backend_handler = MQTTTelemetryHandler(
        SimpleNamespace(publish=bridge.backend_publish),
        TelemetryService(
            TelemetryRepository(cols["vehicle_telemetry"]),
            VehicleRepository(cols["vehicles"], cols["user_vehicles"]),
            vehicle_state_repository=VehicleStateRepository(cols["vehicle_states"]),
        ),
    )
    pub2.record_telemetry(generate_telemetry(state2))
    assert pub2.flush_pending() == 1
    assert outbox2.count_pending("XEV9S000007") == 0
    outbox2.close()


def test_e2e_concurrency_legacy_invalid_inactive_and_outbox_errors(monkeypatch, tmp_path):
    cols, backend_client, bridge, _ = build_e2e_env(monkeypatch)

    state = VehicleState(vehicle_id="XEV9S000007", battery_percentage=80.0)
    coord = StateCoordinator(state)
    mgr = VehicleStateManager(state, coordinator=coord)

    def toggle(i: int) -> None:
        with coord.lock:
            if i % 2 == 0 and state.is_locked:
                mgr.unlock_vehicle()
            elif not state.is_locked:
                mgr.lock_vehicle()

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(toggle, range(20)))
    snap = coord.snapshot()
    assert snap.state_version == state.state_version
    assert snap.operating_state == OperatingState.PARKED

    cols["vehicle_states"].insert_one({
        "vehicle_id": "XEV9S000007", "battery_percentage": 90.0,
        "state_version": 10, "state_hash": "keep-me",
        "updated_at": datetime.now(UTC), "persisted_at": datetime.now(UTC),
    })
    legacy_payload = {
        "vehicle_id": "XEV9S000007", "timestamp": datetime.now(UTC).isoformat(),
        "battery_percentage": 15.0, "estimated_range_km": 50.0, "speed_kph": 0.0,
        "odometer_km": 10.0, "latitude": 12.97, "longitude": 77.59,
        "operating_state": "parked", "is_locked": True, "charging_status": "disconnected",
        "charging_power_kw": 0.0, "cabin_preconditioning_active": False,
    }
    bridge.backend_handler.handle_message(
        SimpleNamespace(topic=bridge.telemetry_topic, payload=json.dumps(legacy_payload).encode())
    )
    assert len(cols["vehicle_telemetry"].docs) == 1
    assert cols["vehicle_states"].docs[0]["battery_percentage"] == 90.0

    cols["vehicles"].docs[0]["is_active"] = False
    with pytest.raises(VehicleInactiveError):
        restore_and_normalize_state(
            "XEV9S000007", backend_client=backend_client,
            simulator_secret="test-test-test-test", state_dir=tmp_path,  # gitleaks:allow
        )

    outbox = TelemetryOutbox(tmp_path / "err_outbox.db")
    mock_conn = MagicMock(spec=sqlite3.Connection)
    mock_conn.in_transaction = True
    mock_conn.execute.side_effect = [None, sqlite3.OperationalError("disk full"), None]
    real_conn = outbox._conn
    outbox._conn = mock_conn
    try:
        with pytest.raises(OutboxStorageError):
            outbox.enqueue("evt-err", "XEV9S000007", {"battery_percentage": 50.0})
    finally:
        outbox._conn = real_conn
        outbox.close()
