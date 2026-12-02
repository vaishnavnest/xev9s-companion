
from datetime import datetime

from backend.app.models.charging_event import (
    create_charging_event_document,
)
from backend.app.repositories.history_query_helpers import (
    build_time_range_filter,
    normalize_utc_timestamps,
    paginate_collection,
    parse_sort_spec,
)
from backend.app.schemas.charging_event import ChargingEvent
from pymongo import DESCENDING
from pymongo.client_session import ClientSession
from pymongo.collection import Collection

ALLOWED_VEHICLE_EVENT_SORT_FIELDS = frozenset({
    "timestamp",
    "processed_at",
    "event_type",
})


class ChargingEventRepository:
    """Handles MongoDB operations for charging lifecycle events."""

    def __init__(self, collection: Collection):
        self.collection = collection

    def save_event(
        self,
        event: ChargingEvent,
        session: ClientSession | None = None,
    ) -> None:
        """Persist an event within an optional transaction."""

        document = create_charging_event_document(event)
        self.collection.insert_one(document, session=session)

    def get_event(self, event_id: str) -> dict | None:
        """Retrieve an event by its identifier."""

        return self.collection.find_one(
            {"event_id": event_id},
            {"_id": 0},
        )

    def get_vehicle_events(
        self,
        vehicle_id: str,
        limit: int = 100,
    ) -> list[dict]:
        """Retrieve recent events for a vehicle."""

        cursor = (
            self.collection.find(
                {"vehicle_id": vehicle_id},
                {"_id": 0},
            )
            .sort("timestamp", DESCENDING)
            .limit(limit)
        )

        return list(cursor)

    def list_vehicle_events(
        self,
        vehicle_id: str,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-timestamp",
        from_time: datetime | None = None,
        to_time: datetime | None = None,
    ) -> tuple[list[dict], int]:
        """Retrieve paginated, filtered vehicle events."""
        query: dict = {"vehicle_id": vehicle_id}
        time_filter = build_time_range_filter(from_time, to_time)
        if time_filter is not None:
            query["timestamp"] = time_filter

        sort_field, sort_direction = parse_sort_spec(
            sort, ALLOWED_VEHICLE_EVENT_SORT_FIELDS
        )
        docs, total_items = paginate_collection(
            self.collection, query, {"_id": 0}, sort_field, sort_direction, page, page_size
        )
        return [
            normalize_utc_timestamps(doc, ("timestamp", "processed_at"))
            for doc in docs
            if doc is not None
        ], total_items

    def get_vehicle_event(self, vehicle_id: str, event_id: str) -> dict | None:
        """Retrieve a single vehicle event by event_id and vehicle_id."""
        doc = self.collection.find_one(
            {"event_id": event_id, "vehicle_id": vehicle_id},
            {"_id": 0},
        )
        return normalize_utc_timestamps(doc, ("timestamp", "processed_at"))
