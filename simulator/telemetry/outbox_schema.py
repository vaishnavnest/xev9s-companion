import os
import re
import sqlite3
from dataclasses import dataclass
from pathlib import Path

_STATE_DIR_ENV = "SIMULATOR_STATE_DIR"


class OutboxError(RuntimeError):
    """Base error raised by the simulator SQLite telemetry outbox."""


class DuplicateOutboxEventError(OutboxError):
    """Raised when inserting an event_id that already exists in the outbox."""


class OutboxStorageError(OutboxError):
    """Raised when SQLite storage fails (e.g. disk full or I/O error)."""


@dataclass(frozen=True, slots=True)
class OutboxEvent:
    """Represents a pending telemetry event stored in the SQLite outbox."""

    event_id: str
    vehicle_id: str
    payload_json: str
    created_at: str
    attempts: int
    last_attempt_at: str | None


def get_outbox_db_path(
    vehicle_id: str,
    state_dir: Path | str | None = None,
) -> Path:
    """Return the SQLite outbox database path for a vehicle."""
    base = (
        Path(state_dir)
        if state_dir is not None
        else Path(
            os.getenv(_STATE_DIR_ENV)
            or (Path(__file__).resolve().parents[1] / ".state")
        )
    )
    safe_id = re.sub(r"[^A-Za-z0-9_.-]", "_", vehicle_id.strip()) or "vehicle"
    return base / f"{safe_id}_outbox.db"


def open_outbox_connection(db_path: Path) -> sqlite3.Connection:
    """Open and initialize the SQLite outbox database with WAL durability."""
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(
        str(db_path),
        timeout=10.0,
        isolation_level=None,
        check_same_thread=False,
    )
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=FULL")
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS telemetry_outbox (
            event_id TEXT PRIMARY KEY NOT NULL CHECK (length(trim(event_id)) > 0),
            vehicle_id TEXT NOT NULL CHECK (length(trim(vehicle_id)) > 0),
            payload_json TEXT NOT NULL CHECK (length(trim(payload_json)) > 0),
            created_at TEXT NOT NULL,
            attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
            last_attempt_at TEXT
        )
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_telemetry_outbox_vehicle_created
        ON telemetry_outbox (vehicle_id, created_at ASC)
        """
    )
    return conn
