from unittest.mock import MagicMock

import pytest

from simulator.vehicle.backend_client import (
    BackendAuthError,
    BackendClient,
    BackendUnavailableError,
    StateConflictError,
    VehicleInactiveError,
)
from simulator.vehicle.startup_restorer import persist_state_snapshot
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_coordinator import StateCoordinator
from simulator.vehicle.state_persistence import load_persisted_state


def test_persist_state_snapshot_writes_outbox_before_put_failure(tmp_path):
    state = VehicleState(vehicle_id="XEV9S000007", battery_percentage=55.0, state_version=3)
    coordinator = StateCoordinator(state)
    client = MagicMock(spec=BackendClient)
    client.put_vehicle_state.side_effect = BackendUnavailableError("offline")

    ok = persist_state_snapshot(coordinator, client, "tok", state_dir=tmp_path)

    assert ok is False
    loaded = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert loaded is not None
    assert loaded["state_version"] == 3
    assert loaded["battery_percentage"] == 55.0


def test_backend_client_http_error_mapping(monkeypatch):
    bc = BackendClient("http://localhost:8000")

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (401, {}))
    with pytest.raises(BackendAuthError):
        bc.authenticate("XEV9S000007", "bad")

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (403, {}))
    with pytest.raises(VehicleInactiveError):
        bc.get_vehicle_state("XEV9S000007", "tok")

    monkeypatch.setattr(
        bc, "_request_json", lambda *a, **kw: (404, {"error": {"code": "VEHICLE_STATE_NOT_FOUND"}})
    )
    assert bc.get_vehicle_state("XEV9S000007", "tok") is None

    monkeypatch.setattr(bc, "_request_json", lambda *a, **kw: (409, {"detail": "stale"}))
    snap = StateCoordinator(VehicleState(vehicle_id="XEV9S000007")).snapshot()
    with pytest.raises(StateConflictError):
        bc.put_vehicle_state("XEV9S000007", snap, "tok")
