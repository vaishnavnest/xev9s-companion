
from datetime import datetime

from backend.app.models.command import create_command_document
from backend.app.repositories.history_query_helpers import (
    build_time_range_filter,
    normalize_utc_timestamps,
    paginate_collection,
    parse_sort_spec,
)
from backend.app.schemas.command import CommandRequest, CommandStatus
from pymongo import DESCENDING
from pymongo.collection import Collection

ALLOWED_COMMAND_SORT_FIELDS = frozenset({
    "requested_at",
    "completed_at",
    "status",
    "operation",
})

COMMAND_SORT_ALIASES = {
    "requestedAt": "requested_at",
    "completedAt": "completed_at",
    "commandType": "operation",
    "command_type": "operation",
}


def _normalize_command_sort(sort: str) -> str:
    prefix = "-" if sort.startswith("-") else ""
    field = sort[1:] if prefix else sort
    return f"{prefix}{COMMAND_SORT_ALIASES.get(field, field)}"


class CommandRepository:
    """Handles MongoDB persistence for remote vehicle commands."""

    def __init__(self, collection: Collection):
        self.collection = collection

    def create_command(
        self,
        user_id: str,
        vehicle_id: str,
        request: CommandRequest,
        idempotency_key: str | None = None,
    ) -> dict:
        """Persist a newly submitted command."""

        document = create_command_document(
            user_id=user_id,
            vehicle_id=vehicle_id,
            request=request,
            idempotency_key=idempotency_key,
        )
        self.collection.insert_one(document)
        return document

    def get_by_idempotency_key(
        self,
        user_id: str,
        vehicle_id: str,
        idempotency_key: str,
    ) -> dict | None:
        """Retrieve an existing command by user, vehicle, and idempotency key."""

        doc = self.collection.find_one(
            {
                "user_id": user_id,
                "vehicle_id": vehicle_id,
                "idempotency_key": idempotency_key,
            },
            {"_id": 0},
        )
        return normalize_utc_timestamps(doc, ("requested_at", "completed_at"))

    def get_command(
        self,
        vehicle_id: str,
        command_id: str,
        user_id: str,
    ) -> dict | None:
        """Retrieve a command belonging to a user and vehicle."""

        return self.collection.find_one(
            {
                "command_id": command_id,
                "vehicle_id": vehicle_id,
                "user_id": user_id,
            },
            {"_id": 0},
        )

    def get_vehicle_commands(
        self,
        vehicle_id: str,
        user_id: str,
        limit: int = 100,
    ) -> list[dict]:
        """Retrieve a user's command history for a vehicle."""

        cursor = (
            self.collection.find(
                {
                    "vehicle_id": vehicle_id,
                    "user_id": user_id,
                },
                {"_id": 0},
            )
            .sort("requested_at", DESCENDING)
            .limit(limit)
        )
        return list(cursor)

    def get_command_for_response(
        self,
        command_id: str,
        vehicle_id: str,
    ) -> dict | None:
        """Retrieve a command for validating a simulator response."""

        return self.collection.find_one(
            {
                "command_id": command_id,
                "vehicle_id": vehicle_id,
            },
            {"_id": 0},
        )

    def update_command_result(
        self,
        command_id: str,
        vehicle_id: str,
        status: CommandStatus,
        completed_at: datetime,
        failure_reason: str | None = None,
    ) -> bool:
        """Record a result only while the command is submitted."""

        if status not in {
            CommandStatus.SUCCEEDED,
            CommandStatus.FAILED,
        }:
            raise ValueError("Invalid execution result status")

        result = self.collection.update_one(
            {
                "command_id": command_id,
                "vehicle_id": vehicle_id,
                "status": CommandStatus.SUBMITTED.value,
            },
            {
                "$set": {
                    "status": status.value,
                    "completed_at": completed_at,
                    "failure_reason": failure_reason,
                }
            },
        )
        return result.modified_count == 1

    def mark_command_timed_out(
        self,
        command_id: str,
        vehicle_id: str,
        completed_at: datetime,
    ) -> bool:
        """Mark a pending command timed out without overwriting final status."""

        result = self.collection.update_one(
            {
                "command_id": command_id,
                "vehicle_id": vehicle_id,
                "status": CommandStatus.SUBMITTED.value,
            },
            {
                "$set": {
                    "status": CommandStatus.TIMED_OUT.value,
                    "completed_at": completed_at,
                    "failure_reason": "Command execution timed out",
                }
            },
        )
        return result.modified_count == 1

    def list_vehicle_commands(
        self,
        vehicle_id: str,
        user_id: str,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-requested_at",
        status_filter: str | None = None,
        operation_filter: str | None = None,
        from_time: datetime | None = None,
        to_time: datetime | None = None,
    ) -> tuple[list[dict], int]:
        """Retrieve paginated, filtered command history for a user and vehicle."""
        query: dict = {"vehicle_id": vehicle_id, "user_id": user_id}
        if status_filter is not None:
            query["status"] = status_filter
        if operation_filter is not None:
            query["operation"] = operation_filter
        time_filter = build_time_range_filter(from_time, to_time)
        if time_filter is not None:
            query["requested_at"] = time_filter

        sort_field, sort_direction = parse_sort_spec(
            _normalize_command_sort(sort), ALLOWED_COMMAND_SORT_FIELDS
        )
        docs, total_items = paginate_collection(
            self.collection, query, {"_id": 0}, sort_field, sort_direction, page, page_size
        )
        return [
            normalize_utc_timestamps(doc, ("requested_at", "completed_at"))
            for doc in docs
            if doc is not None
        ], total_items
