from backend.app.repositories.history_query_helpers import parse_sort_spec

ALLOWED_NOTIFICATION_SORT_FIELDS = frozenset({
    "created_at",
    "read_at",
    "event_type",
})

NOTIFICATION_SORT_ALIASES = {
    "occurredAt": "created_at",
    "occurred_at": "created_at",
    "createdAt": "created_at",
    "readAt": "read_at",
    "eventType": "event_type",
}


def parse_notification_sort(sort: str) -> tuple[str, int]:
    """Normalize camelCase/snake_case notification sort keys and parse direction."""
    prefix = "-" if sort.startswith("-") else ""
    field = sort[1:] if prefix else sort
    normalized = f"{prefix}{NOTIFICATION_SORT_ALIASES.get(field, field)}"
    return parse_sort_spec(normalized, ALLOWED_NOTIFICATION_SORT_FIELDS)
