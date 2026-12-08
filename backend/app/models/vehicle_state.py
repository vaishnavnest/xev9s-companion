from datetime import UTC, datetime
from typing import Any

from backend.app.schemas.vehicle_state import (
    VehicleStateUpsertRequest,
    compute_vehicle_state_hash,
)


def create_vehicle_state_document(
    state: VehicleStateUpsertRequest | dict[str, Any],
    persisted_at: datetime | None = None,
) -> dict[str, Any]:
    """Build a MongoDB document for the vehicle_states collection."""
    document = (
        state.model_dump()
        if isinstance(state, VehicleStateUpsertRequest)
        else dict(state)
    )
    document["vehicle_id"] = str(document["vehicle_id"]).strip()
    if not document.get("state_hash"):
        document["state_hash"] = compute_vehicle_state_hash(document)
    document["persisted_at"] = persisted_at or datetime.now(UTC)
    return document
