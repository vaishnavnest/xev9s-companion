from backend.app.repositories.history_query_helpers import parse_sort_spec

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


def parse_command_sort(sort: str) -> tuple[str, int]:
    """Normalize camelCase/snake_case command sort keys and parse direction."""
    prefix = "-" if sort.startswith("-") else ""
    field = sort[1:] if prefix else sort
    normalized = f"{prefix}{COMMAND_SORT_ALIASES.get(field, field)}"
    return parse_sort_spec(normalized, ALLOWED_COMMAND_SORT_FIELDS)
