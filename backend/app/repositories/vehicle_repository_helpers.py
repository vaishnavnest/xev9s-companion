from datetime import UTC, datetime

from bson import ObjectId

from backend.app.core.connectivity_config import CONNECTIVITY_TIMEOUT_SECONDS


def validate_user_object_id(user_id: str) -> ObjectId:
    """Validate and convert a user identifier string to ObjectId."""
    if not ObjectId.is_valid(user_id):
        raise ValueError("Invalid user identifier")
    return ObjectId(user_id)


def _extract_connectivity(vehicle: dict, now: datetime) -> dict:
    raw_status = vehicle.get("connectivity_status")
    last_comm = vehicle.get("last_communication_at")
    if isinstance(last_comm, datetime):
        if last_comm.tzinfo is None or last_comm.utcoffset() is None:
            last_comm = last_comm.replace(tzinfo=UTC)
        else:
            last_comm = last_comm.astimezone(UTC)
        age = max(0.0, (now - last_comm).total_seconds())
    else:
        last_comm = None
        age = None

    is_online = (
        raw_status == "online"
        and age is not None
        and age <= CONNECTIVITY_TIMEOUT_SECONDS
    )
    return {
        "connectivity_status": "online" if is_online else "offline",
        "last_communication_at": last_comm,
        "seconds_since_last_communication": age,
        "is_stale": not is_online,
    }


def build_user_vehicle_summaries(
    associations: list[dict],
    vehicles: dict[str, dict],
) -> list[dict]:
    """Combine active user associations with vehicle metadata."""
    now = datetime.now(UTC)
    return [
        {
            "vehicle_id": association["vehicle_id"],
            "model": vehicles[association["vehicle_id"]]["model"],
            "association_status": association["association_status"],
            "associated_at": association["associated_at"],
            **_extract_connectivity(vehicles[association["vehicle_id"]], now),
        }
        for association in associations
        if association["vehicle_id"] in vehicles
    ]
