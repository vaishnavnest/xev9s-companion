import hmac
from typing import Any

from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
    VehicleStateNotFoundError,
)
from backend.app.models.vehicle_state import create_vehicle_state_document
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_state_repository import (
    VehicleStateRepository,
)
from backend.app.schemas.vehicle_state import (
    VehicleStateUpsertRequest,
    compute_vehicle_state_hash,
)


class VehicleStateService:
    """Implements retrieval and version-aware persistence for vehicle states."""

    def __init__(
        self,
        vehicle_state_repository: VehicleStateRepository,
        vehicle_repository: VehicleRepository,
    ) -> None:
        self.vehicle_state_repository = vehicle_state_repository
        self.vehicle_repository = vehicle_repository

    def _normalize_vehicle_id(self, vehicle_id: str) -> str:
        normalized = vehicle_id.strip()
        if not normalized:
            raise ValueError("Vehicle identifier cannot be empty")
        return normalized

    def get_vehicle_state(
        self,
        vehicle_id: str,
        user_id: str | None = None,
        simulator_vehicle_id: str | None = None,
    ) -> dict[str, Any]:
        """Retrieve latest persisted state after verifying access and vehicle status."""
        normalized_id = self._normalize_vehicle_id(vehicle_id)
        if self.vehicle_repository.get_active_vehicle_by_id(normalized_id) is None:
            raise VehicleNotActiveError("Vehicle is not registered or active")

        if simulator_vehicle_id is not None:
            if simulator_vehicle_id.strip() != normalized_id:
                raise VehicleAccessDeniedError(
                    "Simulator is not authorized for this vehicle"
                )
        elif user_id is not None:
            if not self.vehicle_repository.is_vehicle_associated_with_user(
                user_id, normalized_id
            ):
                raise VehicleAccessDeniedError(
                    "You do not have access to this vehicle"
                )
        else:
            raise VehicleAccessDeniedError("Authentication principal is required")

        state = self.vehicle_state_repository.get_by_vehicle_id(normalized_id)
        if state is None:
            raise VehicleStateNotFoundError(
                f"No persisted state found for vehicle {normalized_id}"
            )
        return state

    def upsert_vehicle_state(
        self,
        vehicle_id: str,
        payload: VehicleStateUpsertRequest,
        simulator_vehicle_id: str,
    ) -> tuple[dict[str, Any], str]:
        """Validate and atomically persist a newer vehicle state snapshot."""
        normalized_id = self._normalize_vehicle_id(vehicle_id)
        if simulator_vehicle_id.strip() != normalized_id:
            raise VehicleAccessDeniedError(
                "Simulator is not authorized for this vehicle"
            )
        if payload.vehicle_id != normalized_id:
            raise ValueError("Payload vehicle_id does not match path vehicle_id")

        if self.vehicle_repository.get_active_vehicle_by_id(normalized_id) is None:
            raise VehicleNotActiveError("Vehicle is not registered or active")

        expected_hash = compute_vehicle_state_hash(payload.model_dump())
        if payload.state_hash is not None and not hmac.compare_digest(
            payload.state_hash, expected_hash
        ):
            raise ValueError("Provided state_hash does not match vehicle state")

        document = create_vehicle_state_document(
            payload.model_copy(update={"state_hash": expected_hash})
        )
        return self.vehicle_state_repository.upsert_state(document)
