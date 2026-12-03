import math
from datetime import datetime
from typing import Any

from backend.app.schemas.command import (
    CommandListResponse,
    CommandResponse,
    CommandStatus,
    RemoteOperation,
)
from backend.app.schemas.trip import Pagination


def parse_command_filters(
    status: str | None,
    command_type: str | None,
    from_time: datetime | None,
    to_time: datetime | None,
) -> tuple[str | None, str | None]:
    """Validate and normalize command list filter parameters."""
    if from_time is not None and to_time is not None and from_time > to_time:
        raise ValueError("'from' must be earlier than or equal to 'to'")

    normalized_status: str | None = None
    if status is not None and status.strip():
        try:
            normalized_status = CommandStatus(status.strip().lower()).value
        except ValueError as error:
            raise ValueError(f"Unsupported command status: {status}") from error

    normalized_operation: str | None = None
    if command_type is not None and command_type.strip():
        try:
            normalized_operation = RemoteOperation(
                command_type.strip().lower()
            ).value
        except ValueError as error:
            raise ValueError(f"Unsupported command type: {command_type}") from error

    return normalized_status, normalized_operation


def build_command_list_response(
    items: list[dict[str, Any]],
    page: int,
    page_size: int,
    total_items: int,
) -> CommandListResponse:
    """Build a paginated CommandListResponse."""
    total_pages = math.ceil(total_items / page_size) if total_items > 0 else 0
    return CommandListResponse(
        items=[CommandResponse.model_validate(item) for item in items],
        pagination=Pagination(
            page=page,
            page_size=page_size,
            total_items=total_items,
            total_pages=total_pages,
        ),
    )
