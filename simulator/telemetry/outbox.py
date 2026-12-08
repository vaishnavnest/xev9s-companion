import json
import sqlite3
from datetime import UTC, datetime
from pathlib import Path
from threading import Lock
from typing import Any

from simulator.telemetry.outbox_schema import (
    DuplicateOutboxEventError,
    OutboxError,
    OutboxEvent,
    OutboxStorageError,
    get_outbox_db_path,
    open_outbox_connection,
)

__all__ = [
    "DuplicateOutboxEventError",
    "OutboxError",
    "OutboxEvent",
    "OutboxStorageError",
    "TelemetryOutbox",
    "get_outbox_db_path",
]


class TelemetryOutbox:
    """Crash-safe SQLite outbox for unacknowledged vehicle telemetry events."""

    def __init__(self, db_path: Path | str) -> None:
        self.db_path = Path(db_path)
        self._lock = Lock()
        self._conn: sqlite3.Connection | None = None
        try:
            self._conn = open_outbox_connection(self.db_path)
        except (OSError, sqlite3.Error) as exc:
            raise OutboxStorageError(
                f"Failed to initialize SQLite outbox at {self.db_path}: {exc}"
            ) from exc

    def _require_conn(self) -> sqlite3.Connection:
        if self._conn is None:
            raise OutboxStorageError("Telemetry outbox connection is closed")
        return self._conn

    def enqueue(
        self,
        event_id: str,
        vehicle_id: str,
        payload: dict[str, Any] | str,
        created_at: datetime | None = None,
    ) -> OutboxEvent:
        """Durably insert a telemetry event into SQLite before MQTT publish."""
        norm_event_id = event_id.strip()
        norm_vehicle_id = vehicle_id.strip()
        if not norm_event_id or not norm_vehicle_id:
            raise ValueError("event_id and vehicle_id must be non-empty")

        payload_json = (
            payload
            if isinstance(payload, str)
            else json.dumps(payload, separators=(",", ":"))
        )
        if not payload_json.strip():
            raise ValueError("payload_json cannot be empty")
        ts = (created_at or datetime.now(UTC)).isoformat()

        with self._lock:
            conn = self._require_conn()
            try:
                conn.execute("BEGIN IMMEDIATE")
                conn.execute(
                    """
                    INSERT INTO telemetry_outbox (
                        event_id, vehicle_id, payload_json, created_at, attempts, last_attempt_at
                    ) VALUES (?, ?, ?, ?, 0, NULL)
                    """,
                    (norm_event_id, norm_vehicle_id, payload_json, ts),
                )
                conn.execute("COMMIT")
            except sqlite3.IntegrityError as exc:
                self._safe_rollback(conn)
                raise DuplicateOutboxEventError(
                    f"Duplicate event_id in outbox: {norm_event_id}"
                ) from exc
            except sqlite3.Error as exc:
                self._safe_rollback(conn)
                raise OutboxStorageError(
                    f"Failed to enqueue telemetry event {norm_event_id}: {exc}"
                ) from exc

        return OutboxEvent(norm_event_id, norm_vehicle_id, payload_json, ts, 0, None)

    def get_pending(self, vehicle_id: str, limit: int = 100) -> list[OutboxEvent]:
        """Retrieve pending events ordered by creation time."""
        if limit <= 0:
            raise ValueError("limit must be positive")
        with self._lock:
            conn = self._require_conn()
            try:
                rows = conn.execute(
                    """
                    SELECT event_id, vehicle_id, payload_json, created_at, attempts, last_attempt_at
                    FROM telemetry_outbox
                    WHERE vehicle_id = ?
                    ORDER BY created_at ASC, rowid ASC
                    LIMIT ?
                    """,
                    (vehicle_id.strip(), limit),
                ).fetchall()
            except sqlite3.Error as exc:
                raise OutboxStorageError(f"Failed to read pending events: {exc}") from exc

        return [
            OutboxEvent(
                row["event_id"], row["vehicle_id"], row["payload_json"],
                row["created_at"], int(row["attempts"]), row["last_attempt_at"],
            )
            for row in rows
        ]

    def record_attempt(self, event_id: str, attempted_at: datetime | None = None) -> None:
        """Increment attempt counter and update last_attempt_at for an event."""
        ts = (attempted_at or datetime.now(UTC)).isoformat()
        with self._lock:
            conn = self._require_conn()
            try:
                conn.execute("BEGIN IMMEDIATE")
                conn.execute(
                    "UPDATE telemetry_outbox SET attempts = attempts + 1, last_attempt_at = ? WHERE event_id = ?",
                    (ts, event_id.strip()),
                )
                conn.execute("COMMIT")
            except sqlite3.Error as exc:
                self._safe_rollback(conn)
                raise OutboxStorageError(
                    f"Failed to record attempt for {event_id}: {exc}"
                ) from exc

    def delete_acknowledged(self, event_id: str, vehicle_id: str) -> bool:
        """Delete an event only after backend application acknowledgement."""
        with self._lock:
            conn = self._require_conn()
            try:
                conn.execute("BEGIN IMMEDIATE")
                cursor = conn.execute(
                    "DELETE FROM telemetry_outbox WHERE event_id = ? AND vehicle_id = ?",
                    (event_id.strip(), vehicle_id.strip()),
                )
                conn.execute("COMMIT")
                return cursor.rowcount > 0
            except sqlite3.Error as exc:
                self._safe_rollback(conn)
                raise OutboxStorageError(
                    f"Failed to delete acknowledged event {event_id}: {exc}"
                ) from exc

    def count_pending(self, vehicle_id: str) -> int:
        """Return the number of unacknowledged events for a vehicle."""
        with self._lock:
            conn = self._require_conn()
            try:
                row = conn.execute(
                    "SELECT COUNT(*) AS cnt FROM telemetry_outbox WHERE vehicle_id = ?",
                    (vehicle_id.strip(),),
                ).fetchone()
                return int(row["cnt"]) if row is not None else 0
            except sqlite3.Error as exc:
                raise OutboxStorageError(f"Failed to count pending events: {exc}") from exc

    def _safe_rollback(self, conn: sqlite3.Connection) -> None:
        try:
            if conn.in_transaction:
                conn.execute("ROLLBACK")
        except sqlite3.Error:
            pass  # Best-effort rollback on failed transaction

    def close(self) -> None:
        """Close the SQLite connection cleanly."""
        with self._lock:
            if self._conn is not None:
                self._conn.close()
                self._conn = None
