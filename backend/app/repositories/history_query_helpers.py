from datetime import UTC, datetime
from typing import Any

from pymongo import ASCENDING, DESCENDING
from pymongo.collection import Collection


def parse_sort_spec(
    sort: str,
    allowed_fields: frozenset[str],
    field_map: dict[str, str] | None = None,
) -> tuple[str, int]:
    """Parse and validate a sort query parameter against an allowlist."""
    if not sort or sort in {"+", "-"}:
        raise ValueError(f"Invalid sort specification: '{sort}'")

    if sort.startswith("-"):
        direction = DESCENDING
        raw_field = sort[1:]
    elif sort.startswith("+"):
        direction = ASCENDING
        raw_field = sort[1:]
    else:
        direction = ASCENDING
        raw_field = sort

    if not raw_field or raw_field.startswith(("+", "-")):
        raise ValueError(f"Invalid sort specification: '{sort}'")

    mapped = field_map.get(raw_field, raw_field) if field_map else raw_field
    if mapped not in allowed_fields:
        raise ValueError(f"Unsupported sort field: '{raw_field}'")

    return mapped, direction


def build_time_range_filter(
    from_time: datetime | None,
    to_time: datetime | None,
) -> dict[str, datetime] | None:
    """Build an inclusive MongoDB timestamp range filter."""
    time_filter: dict[str, datetime] = {}
    if from_time is not None:
        time_filter["$gte"] = from_time
    if to_time is not None:
        time_filter["$lte"] = to_time
    return time_filter or None


def normalize_utc_timestamps(
    document: dict[str, Any] | None,
    fields: tuple[str, ...],
) -> dict[str, Any] | None:
    """Ensure datetime fields on a MongoDB document are timezone-aware UTC."""
    if document is None:
        return None
    for field in fields:
        value = document.get(field)
        if isinstance(value, datetime):
            if value.tzinfo is None or value.utcoffset() is None:
                document[field] = value.replace(tzinfo=UTC)
            else:
                document[field] = value.astimezone(UTC)
    return document


def paginate_collection(
    collection: Collection,
    query: dict[str, Any],
    projection: dict[str, int] | None,
    sort_field: str,
    sort_direction: int,
    page: int,
    page_size: int,
) -> tuple[list[dict[str, Any]], int]:
    """Execute a paginated, sorted MongoDB query and return (items, total)."""
    total_items = collection.count_documents(query)
    cursor = (
        collection.find(query, projection)
        .sort([(sort_field, sort_direction)])
        .skip((page - 1) * page_size)
        .limit(page_size)
    )
    return list(cursor), total_items
