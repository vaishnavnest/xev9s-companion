
from datetime import UTC, datetime

from backend.app.schemas.telemetry import TelemetryPayload


def create_telemetry_document(
    telemetry: TelemetryPayload,
) -> dict:
    """Build a MongoDB document from validated vehicle telemetry."""

    document = telemetry.model_dump()
    for optional_key in ("event_id", "state_version", "state_hash"):
        if document.get(optional_key) is None:
            document.pop(optional_key, None)
    document["received_at"] = datetime.now(UTC)

    return document
