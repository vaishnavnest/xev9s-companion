import logging
from datetime import UTC, datetime
from enum import Enum
from typing import Any

from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.errors import PyMongoError

logger = logging.getLogger(__name__)

_CONNECTIVITY_PROJECTION = {
    "_id": 0,
    "vehicle_id": 1,
    "is_active": 1,
    "connectivity_status": 1,
    "last_communication_at": 1,
    "connectivity_changed_at": 1,
}


class ConnectivityStatus(str, Enum):
    """Persisted vehicle connectivity states."""

    ONLINE = "online"
    OFFLINE = "offline"


def _ensure_utc(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        return value.replace(tzinfo=UTC)
    return value.astimezone(UTC)


def _normalize_doc(document: dict[str, Any]) -> dict[str, Any]:
    normalized = dict(document)
    for field in ("last_communication_at", "connectivity_changed_at"):
        ts = normalized.get(field)
        if isinstance(ts, datetime):
            normalized[field] = _ensure_utc(ts)
    return normalized


class ConnectivityRepository:
    """Handles atomic MongoDB connectivity state operations on vehicles."""

    def __init__(self, vehicles_collection: Collection) -> None:
        self.collection = vehicles_collection

    def get_vehicle_connectivity(self, vehicle_id: str) -> dict[str, Any] | None:
        """Read connectivity fields for an active vehicle."""
        try:
            doc = self.collection.find_one(
                {"vehicle_id": vehicle_id, "is_active": True},
                projection=_CONNECTIVITY_PROJECTION,
            )
        except PyMongoError:
            logger.exception("Failed to read connectivity for vehicle %s", vehicle_id)
            raise
        return _normalize_doc(doc) if doc is not None else None

    def find_stale_online_vehicles(
        self,
        stale_before: datetime,
        limit: int = 100,
    ) -> list[dict[str, Any]]:
        """Retrieve active online vehicles whose communication is stale."""
        cutoff = _ensure_utc(stale_before)
        try:
            cursor = self.collection.find(
                {
                    "is_active": True,
                    "connectivity_status": ConnectivityStatus.ONLINE.value,
                    "last_communication_at": {"$lt": cutoff},
                },
                projection=_CONNECTIVITY_PROJECTION,
            ).limit(limit)
            return [_normalize_doc(doc) for doc in cursor]
        except PyMongoError:
            logger.exception("Failed to query stale online vehicles")
            raise

    def record_communication(
        self,
        vehicle_id: str,
        communicated_at: datetime,
    ) -> tuple[dict[str, Any] | None, ConnectivityStatus | None]:
        """Atomically record communication and return (doc, previous_status)."""
        timestamp = _ensure_utc(communicated_at)
        try:
            online_doc = self._refresh_online_timestamp(vehicle_id, timestamp)
            if online_doc is not None:
                return _normalize_doc(online_doc), ConnectivityStatus.ONLINE

            before_doc = self._transition_to_online(vehicle_id, timestamp)
            if before_doc is not None:
                prev_raw = before_doc.get("connectivity_status")
                prev_status = (
                    ConnectivityStatus(prev_raw)
                    if prev_raw == ConnectivityStatus.OFFLINE.value
                    else None
                )
                prev_ts = before_doc.get("last_communication_at")
                effective_ts = (
                    max(_ensure_utc(prev_ts), timestamp)
                    if isinstance(prev_ts, datetime)
                    else timestamp
                )
                updated_doc = {
                    "vehicle_id": before_doc.get("vehicle_id", vehicle_id),
                    "is_active": before_doc.get("is_active", True),
                    "connectivity_status": ConnectivityStatus.ONLINE.value,
                    "last_communication_at": effective_ts,
                    "connectivity_changed_at": timestamp,
                }
                return updated_doc, prev_status

            retry_doc = self._refresh_online_timestamp(vehicle_id, timestamp)
            if retry_doc is not None:
                return _normalize_doc(retry_doc), ConnectivityStatus.ONLINE
            return None, None
        except PyMongoError:
            logger.exception(
                "Failed to record communication for vehicle %s", vehicle_id
            )
            raise

    def mark_vehicle_offline(
        self,
        vehicle_id: str,
        stale_before: datetime,
        changed_at: datetime,
    ) -> dict[str, Any] | None:
        """Atomically mark an online vehicle offline if still stale."""
        cutoff = _ensure_utc(stale_before)
        transition_time = _ensure_utc(changed_at)
        try:
            doc = self.collection.find_one_and_update(
                {
                    "vehicle_id": vehicle_id,
                    "is_active": True,
                    "connectivity_status": ConnectivityStatus.ONLINE.value,
                    "last_communication_at": {"$lt": cutoff},
                },
                {
                    "$set": {
                        "connectivity_status": ConnectivityStatus.OFFLINE.value,
                        "connectivity_changed_at": transition_time,
                    }
                },
                projection=_CONNECTIVITY_PROJECTION,
                return_document=ReturnDocument.AFTER,
            )
        except PyMongoError:
            logger.exception("Failed to mark vehicle %s offline", vehicle_id)
            raise
        return _normalize_doc(doc) if doc is not None else None

    def _refresh_online_timestamp(
        self, vehicle_id: str, communicated_at: datetime
    ) -> dict[str, Any] | None:
        return self.collection.find_one_and_update(
            {
                "vehicle_id": vehicle_id,
                "is_active": True,
                "connectivity_status": ConnectivityStatus.ONLINE.value,
            },
            {"$max": {"last_communication_at": communicated_at}},
            projection=_CONNECTIVITY_PROJECTION,
            return_document=ReturnDocument.AFTER,
        )

    def _transition_to_online(
        self, vehicle_id: str, communicated_at: datetime
    ) -> dict[str, Any] | None:
        return self.collection.find_one_and_update(
            {
                "vehicle_id": vehicle_id,
                "is_active": True,
                "connectivity_status": {"$ne": ConnectivityStatus.ONLINE.value},
            },
            {
                "$set": {
                    "connectivity_status": ConnectivityStatus.ONLINE.value,
                    "connectivity_changed_at": communicated_at,
                },
                "$max": {"last_communication_at": communicated_at},
            },
            projection=_CONNECTIVITY_PROJECTION,
            return_document=ReturnDocument.BEFORE,
        )
