from datetime import datetime

from backend.app.models.telemetry import create_telemetry_document
from backend.app.repositories.history_query_helpers import (
    build_time_range_filter,
    normalize_utc_timestamps,
    paginate_collection,
    parse_sort_spec,
)
from backend.app.schemas.telemetry import TelemetryPayload
from bson import ObjectId
from pymongo import DESCENDING
from pymongo.collection import Collection
from pymongo.errors import DuplicateKeyError

ALLOWED_TELEMETRY_SORT_FIELDS = frozenset({
    "timestamp",
    "received_at",
    "battery_percentage",
    "speed_kph",
    "odometer_km",
})


def _prepare_telemetry_doc(doc: dict | None) -> dict | None:
    if doc is None:
        return None
    normalized = normalize_utc_timestamps(doc, ("timestamp", "received_at"))
    if normalized is not None and "_id" in normalized:
        normalized["record_id"] = str(normalized["_id"])
    return normalized


class TelemetryRepository:
    """Handles MongoDB operations for vehicle telemetry."""

    def __init__(self, collection: Collection):
        self.collection = collection

    def save_telemetry(
        self,
        telemetry: TelemetryPayload,
        raw_odometer_km: float | None = None,
    ) -> dict:
        """Persist a validated telemetry record."""
        document, _ = self.save_telemetry_idempotent(
            telemetry, raw_odometer_km=raw_odometer_km
        )
        return document

    def save_telemetry_idempotent(
        self,
        telemetry: TelemetryPayload,
        raw_odometer_km: float | None = None,
    ) -> tuple[dict, bool]:
        """Persist telemetry idempotently, returning (document, created)."""
        document = create_telemetry_document(telemetry)
        if raw_odometer_km is not None:
            document["raw_odometer_km"] = raw_odometer_km
        try:
            result = self.collection.insert_one(document)
        except DuplicateKeyError:
            if telemetry.event_id is None:
                raise
            existing = self.get_telemetry_by_event_id(
                telemetry.vehicle_id, telemetry.event_id
            )
            if existing is None:
                raise
            return existing, False

        document["_id"] = result.inserted_id
        return document, True

    def get_telemetry_by_event_id(
        self,
        vehicle_id: str,
        event_id: str,
    ) -> dict | None:
        """Retrieve a telemetry record by vehicle_id and event_id."""
        doc = self.collection.find_one(
            {"vehicle_id": vehicle_id, "event_id": event_id}
        )
        return _prepare_telemetry_doc(doc)

    def get_latest_telemetry(self, vehicle_id: str) -> dict | None:
        """Retrieve the latest telemetry record for a vehicle."""

        return self.collection.find_one(
            {"vehicle_id": vehicle_id},
            sort=[("timestamp", DESCENDING)],
        )

    def get_telemetry_history(
        self,
        vehicle_id: str,
        start_time: datetime,
        end_time: datetime,
        limit: int = 100,
    ) -> list[dict]:
        """Retrieve telemetry records within a time range."""

        cursor = (
            self.collection.find(
                {
                    "vehicle_id": vehicle_id,
                    "timestamp": {
                        "$gte": start_time,
                        "$lte": end_time,
                    },
                }
            )
            .sort("timestamp", DESCENDING)
            .limit(limit)
        )

        return list(cursor)

    def get_latest_valid_location(self, vehicle_id: str) -> dict | None:
        """Retrieve the latest telemetry record with valid GPS coordinates."""

        return self.collection.find_one(
            {
                "vehicle_id": vehicle_id,
                "latitude": {"$exists": True, "$ne": None},
                "longitude": {"$exists": True, "$ne": None},
            },
            sort=[("timestamp", DESCENDING)],
        )

    def list_telemetry_history(
        self,
        vehicle_id: str,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-timestamp",
        from_time: datetime | None = None,
        to_time: datetime | None = None,
    ) -> tuple[list[dict], int]:
        """Retrieve paginated, sorted telemetry history for a vehicle."""
        query: dict = {"vehicle_id": vehicle_id}
        time_filter = build_time_range_filter(from_time, to_time)
        if time_filter is not None:
            query["timestamp"] = time_filter

        sort_field, sort_direction = parse_sort_spec(sort, ALLOWED_TELEMETRY_SORT_FIELDS)
        docs, total_items = paginate_collection(
            self.collection, query, None, sort_field, sort_direction, page, page_size
        )
        return [_prepare_telemetry_doc(doc) for doc in docs if doc is not None], total_items

    def get_telemetry_by_id(self, vehicle_id: str, record_id: str) -> dict | None:
        """Retrieve a single telemetry record by MongoDB ObjectId."""
        if not ObjectId.is_valid(record_id):
            raise ValueError("Invalid telemetry record identifier")
        doc = self.collection.find_one(
            {"_id": ObjectId(record_id), "vehicle_id": vehicle_id}
        )
        return _prepare_telemetry_doc(doc)
