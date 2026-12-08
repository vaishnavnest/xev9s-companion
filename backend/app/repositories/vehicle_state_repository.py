from typing import Any

from backend.app.core.exceptions import (
    StaleStateVersionError,
    StateHashConflictError,
)
from backend.app.repositories.history_query_helpers import normalize_utc_timestamps
from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.errors import DuplicateKeyError


def _prepare_vehicle_state_doc(doc: dict[str, Any] | None) -> dict[str, Any] | None:
    if doc is None:
        return None
    return normalize_utc_timestamps(doc, ("updated_at", "persisted_at"))


class VehicleStateRepository:
    """Handles MongoDB operations for latest vehicle state snapshots."""

    def __init__(self, collection: Collection):
        self.collection = collection

    def get_by_vehicle_id(self, vehicle_id: str) -> dict[str, Any] | None:
        """Retrieve the persisted state document for a vehicle."""
        doc = self.collection.find_one({"vehicle_id": vehicle_id})
        return _prepare_vehicle_state_doc(doc)

    def upsert_state(self, document: dict[str, Any]) -> tuple[dict[str, Any], str]:
        """Atomically persist state only if incoming state_version is newer.

        Returns (persisted_document, status) where status is one of:
        'created', 'updated', or 'unchanged'.
        Raises StaleStateVersionError if persisted state_version is newer, or
        StateHashConflictError if same state_version has a different state_hash.
        """
        vehicle_id = document["vehicle_id"]
        incoming_version = int(document["state_version"])
        incoming_hash = document.get("state_hash")
        set_payload = {k: v for k, v in document.items() if k != "_id"}

        updated = self.collection.find_one_and_update(
            {
                "vehicle_id": vehicle_id,
                "state_version": {"$lt": incoming_version},
            },
            {"$set": set_payload},
            return_document=ReturnDocument.AFTER,
        )
        if updated is not None:
            prepared = _prepare_vehicle_state_doc(updated)
            assert prepared is not None
            return prepared, "updated"

        existing = self.get_by_vehicle_id(vehicle_id)
        if existing is None:
            insert_doc = dict(set_payload)
            try:
                result = self.collection.insert_one(insert_doc)
                insert_doc["_id"] = result.inserted_id
                prepared = _prepare_vehicle_state_doc(insert_doc)
                assert prepared is not None
                return prepared, "created"
            except DuplicateKeyError:
                existing = self.get_by_vehicle_id(vehicle_id)
                if existing is None:
                    raise

        existing_version = int(existing["state_version"])
        if existing_version > incoming_version:
            raise StaleStateVersionError(
                f"Incoming state_version {incoming_version} is older than "
                f"persisted version {existing_version}"
            )

        if existing_version < incoming_version:
            retried = self.collection.find_one_and_update(
                {
                    "vehicle_id": vehicle_id,
                    "state_version": {"$lt": incoming_version},
                },
                {"$set": set_payload},
                return_document=ReturnDocument.AFTER,
            )
            if retried is not None:
                prepared = _prepare_vehicle_state_doc(retried)
                assert prepared is not None
                return prepared, "updated"
            raise StaleStateVersionError(
                f"Concurrent update superseded incoming state_version {incoming_version}"
            )

        if existing.get("state_hash") == incoming_hash:
            return existing, "unchanged"

        raise StateHashConflictError(
            f"State conflict at state_version {incoming_version} for vehicle {vehicle_id}"
        )
