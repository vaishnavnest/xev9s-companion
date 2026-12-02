from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from enum import Enum
from typing import Any

from backend.app.core.connectivity_config import CONNECTIVITY_TIMEOUT_SECONDS
from backend.app.core.exceptions import VehicleNotActiveError
from backend.app.repositories.connectivity_repository import (
    ConnectivityRepository,
    ConnectivityStatus,
)


class ConnectivityTransition(str, Enum):
    """Connectivity state transition outcomes."""

    NONE = "none"
    INITIAL_ONLINE = "initial_online"
    RESTORED_ONLINE = "restored_online"
    BECAME_OFFLINE = "became_offline"


@dataclass(frozen=True)
class ConnectivityResult:
    """Structured result returned after processing connectivity state."""

    vehicle_id: str
    status: ConnectivityStatus
    transition: ConnectivityTransition
    last_communication_at: datetime | None
    connectivity_changed_at: datetime | None

    @property
    def transitioned(self) -> bool:
        """Return True for genuine connectivity state transitions."""
        return self.transition in (
            ConnectivityTransition.RESTORED_ONLINE,
            ConnectivityTransition.BECAME_OFFLINE,
        )


def _validate_vehicle_id(vehicle_id: str) -> str:
    if not isinstance(vehicle_id, str):
        raise TypeError("Vehicle identifier must be a string")
    normalized = vehicle_id.strip()
    if not normalized:
        raise ValueError("Vehicle identifier cannot be empty")
    return normalized


def _normalize_timestamp(value: datetime | None) -> datetime:
    if value is None:
        return datetime.now(UTC)
    if not isinstance(value, datetime):
        raise TypeError("Timestamp must be a datetime")
    if value.tzinfo is None or value.utcoffset() is None:
        return value.replace(tzinfo=UTC)
    return value.astimezone(UTC)


class ConnectivityService:
    """Manages vehicle connectivity state and transition detection."""

    def __init__(
        self,
        connectivity_repository: ConnectivityRepository,
        timeout_seconds: int = CONNECTIVITY_TIMEOUT_SECONDS,
    ) -> None:
        if timeout_seconds <= 0:
            raise ValueError("timeout_seconds must be positive")
        self.repository = connectivity_repository
        self.timeout_seconds = timeout_seconds

    def process_communication(
        self,
        vehicle_id: str,
        communicated_at: datetime | None = None,
    ) -> ConnectivityResult:
        """Record valid vehicle communication and report any restoration."""
        normalized_id = _validate_vehicle_id(vehicle_id)
        timestamp = _normalize_timestamp(communicated_at)

        updated_doc, previous_status = self.repository.record_communication(
            normalized_id,
            timestamp,
        )
        if updated_doc is None:
            raise VehicleNotActiveError("Vehicle is not registered or active")

        if previous_status is None:
            transition = ConnectivityTransition.INITIAL_ONLINE
        elif previous_status == ConnectivityStatus.OFFLINE:
            transition = ConnectivityTransition.RESTORED_ONLINE
        else:
            transition = ConnectivityTransition.NONE

        return ConnectivityResult(
            vehicle_id=normalized_id,
            status=ConnectivityStatus.ONLINE,
            transition=transition,
            last_communication_at=updated_doc.get("last_communication_at"),
            connectivity_changed_at=updated_doc.get("connectivity_changed_at"),
        )

    def mark_vehicle_offline(
        self,
        vehicle_id: str,
        as_of: datetime | None = None,
    ) -> ConnectivityResult | None:
        """Conditionally mark a stale vehicle offline; return result if changed."""
        normalized_id = _validate_vehicle_id(vehicle_id)
        now = _normalize_timestamp(as_of)
        stale_before = now - timedelta(seconds=self.timeout_seconds)

        updated_doc = self.repository.mark_vehicle_offline(
            vehicle_id=normalized_id,
            stale_before=stale_before,
            changed_at=now,
        )
        if updated_doc is None:
            return None

        return ConnectivityResult(
            vehicle_id=normalized_id,
            status=ConnectivityStatus.OFFLINE,
            transition=ConnectivityTransition.BECAME_OFFLINE,
            last_communication_at=updated_doc.get("last_communication_at"),
            connectivity_changed_at=updated_doc.get("connectivity_changed_at"),
        )

    def get_stale_vehicles(
        self,
        as_of: datetime | None = None,
        limit: int = 100,
    ) -> list[dict[str, Any]]:
        """Retrieve active online vehicles that have exceeded the timeout."""
        if limit <= 0:
            raise ValueError("limit must be positive")
        now = _normalize_timestamp(as_of)
        stale_before = now - timedelta(seconds=self.timeout_seconds)
        return self.repository.find_stale_online_vehicles(
            stale_before=stale_before,
            limit=limit,
        )

    def get_vehicle_connectivity(
        self, vehicle_id: str
    ) -> dict[str, Any] | None:
        """Retrieve current connectivity state for an active vehicle."""
        normalized_id = _validate_vehicle_id(vehicle_id)
        return self.repository.get_vehicle_connectivity(normalized_id)
