from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
    VehicleStateNotFoundError,
)
from backend.app.schemas.vehicle_state import (
    VehicleStateUpsertRequest,
    compute_vehicle_state_hash,
)
from backend.app.services.vehicle_state_service import VehicleStateService


def _valid_request(vehicle_id: str = "XEV9S000007", version: int = 1) -> VehicleStateUpsertRequest:
    return VehicleStateUpsertRequest(
        vehicle_id=vehicle_id,
        battery_percentage=80.0,
        estimated_range_km=300.0,
        odometer_km=12.5,
        latitude=12.9716,
        longitude=77.5946,
        speed_kph=0.0,
        operating_state="parked",
        is_locked=True,
        charging_status="disconnected",
        charging_power_kw=0.0,
        cabin_preconditioning_active=False,
        state_version=version,
        updated_at=datetime.now(UTC),
    )


def test_get_vehicle_state_for_associated_user():
    state_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    state_repo.get_by_vehicle_id.return_value = {"vehicle_id": "XEV9S000007", "state_version": 2}
    service = VehicleStateService(state_repo, vehicle_repo)

    result = service.get_vehicle_state("XEV9S000007", user_id="user-1")
    assert result["state_version"] == 2


def test_get_vehicle_state_for_simulator():
    state_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    state_repo.get_by_vehicle_id.return_value = {"vehicle_id": "XEV9S000007", "state_version": 1}
    service = VehicleStateService(state_repo, vehicle_repo)

    result = service.get_vehicle_state("XEV9S000007", simulator_vehicle_id="XEV9S000007")
    assert result["state_version"] == 1


def test_get_vehicle_state_inactive_vehicle_raises():
    service = VehicleStateService(MagicMock(), MagicMock())
    service.vehicle_repository.get_active_vehicle_by_id.return_value = None

    with pytest.raises(VehicleNotActiveError):
        service.get_vehicle_state("XEV9S000007", simulator_vehicle_id="XEV9S000007")


def test_get_vehicle_state_access_denied_for_unassociated_user():
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    vehicle_repo.is_vehicle_associated_with_user.return_value = False
    service = VehicleStateService(MagicMock(), vehicle_repo)

    with pytest.raises(VehicleAccessDeniedError):
        service.get_vehicle_state("XEV9S000007", user_id="user-2")


def test_get_vehicle_state_not_found_raises():
    state_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    state_repo.get_by_vehicle_id.return_value = None
    service = VehicleStateService(state_repo, vehicle_repo)

    with pytest.raises(VehicleStateNotFoundError):
        service.get_vehicle_state("XEV9S000007", simulator_vehicle_id="XEV9S000007")


def test_upsert_vehicle_state_computes_hash_and_persists():
    state_repo = MagicMock()
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    state_repo.upsert_state.side_effect = lambda doc: (doc, "created")
    service = VehicleStateService(state_repo, vehicle_repo)

    req = _valid_request()
    saved, status = service.upsert_vehicle_state("XEV9S000007", req, "XEV9S000007")

    assert status == "created"
    assert saved["state_hash"] == compute_vehicle_state_hash(req.model_dump())


def test_upsert_vehicle_state_rejects_mismatched_hash():
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV9S000007", "is_active": True}
    service = VehicleStateService(MagicMock(), vehicle_repo)

    req = _valid_request().model_copy(update={"state_hash": "tampered-hash"})
    with pytest.raises(ValueError, match="state_hash"):
        service.upsert_vehicle_state("XEV9S000007", req, "XEV9S000007")


def test_upsert_vehicle_state_rejects_mismatched_simulator():
    service = VehicleStateService(MagicMock(), MagicMock())
    with pytest.raises(VehicleAccessDeniedError):
        service.upsert_vehicle_state("XEV9S000007", _valid_request(), "OTHER-VEH")
