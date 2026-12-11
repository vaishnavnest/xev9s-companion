from datetime import UTC, datetime
from unittest.mock import MagicMock, patch

from simulator.vehicle.backend_client import BackendClient
from simulator.vehicle.startup_restorer import restore_and_normalize_state
from simulator.vehicle.state import VehicleState
from simulator.vehicle.state_coordinator import compute_state_hash
from simulator.vehicle.state_persistence import (
    load_persisted_state,
    save_persisted_state,
)


def _remote_record(
    *,
    odometer_km: float = 5.1655,
    state_version: int = 39,
) -> dict:
    record = {
        "vehicle_id": "XEV9S000007",
        "battery_percentage": 78.8976,
        "estimated_range_km": 295.8662,
        "odometer_km": odometer_km,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "speed_kph": 0.0,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
        "state_version": state_version,
        "updated_at": datetime.now(UTC).isoformat(),
    }
    record["state_hash"] = compute_state_hash(record)
    return record


def test_restore_overwrites_stale_local_when_backend_version_is_newer(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=4.1332,
        latitude=12.9716,
        longitude=77.5946,
        state_version=35,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    state, _, _ = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    persisted = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["state_version"] == 39
    assert persisted["odometer_km"] == 5.1655
    assert persisted["state_hash"] == remote["state_hash"]
    client.put_vehicle_state.assert_not_called()


def test_restore_overwrites_local_when_versions_equal_and_hashes_differ(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=4.1332,
        latitude=12.9716,
        longitude=77.5946,
        state_version=39,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    state, _, _ = restore_and_normalize_state(
        vehicle_id="XEV9S000007",
        backend_client=client,
        simulator_secret="test-test-test-test",  # gitleaks:allow
        state_dir=tmp_path,
    )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    persisted = load_persisted_state("XEV9S000007", state_dir=tmp_path)
    assert persisted is not None
    assert persisted["odometer_km"] == 5.1655
    assert persisted["state_hash"] == remote["state_hash"]
    client.put_vehicle_state.assert_not_called()


def test_restore_skips_disk_write_when_versions_and_hashes_match(tmp_path):
    local = VehicleState(
        vehicle_id="XEV9S000007",
        battery_percentage=78.8976,
        estimated_range_km=295.8662,
        odometer_km=5.1655,
        latitude=12.9716,
        longitude=77.5946,
        state_version=39,
    )
    save_persisted_state(local, state_dir=tmp_path)

    remote = _remote_record(odometer_km=5.1655, state_version=39)
    client = MagicMock(spec=BackendClient)
    client.authenticate.return_value = "sim-jwt"
    client.get_vehicle_state.return_value = remote

    with patch("simulator.vehicle.startup_restorer.save_persisted_state") as mock_save:
        state, _, _ = restore_and_normalize_state(
            vehicle_id="XEV9S000007",
            backend_client=client,
            simulator_secret="test-test-test-test",  # gitleaks:allow
            state_dir=tmp_path,
        )

    assert state.state_version == 39
    assert state.odometer_km == 5.1655
    mock_save.assert_not_called()
    client.put_vehicle_state.assert_not_called()
