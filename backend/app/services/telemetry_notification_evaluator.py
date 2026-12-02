from datetime import UTC, datetime
from threading import Lock
from typing import Any

from backend.app.core.notification_config import (
    LOW_BATTERY_REARM_PERCENT,
    LOW_BATTERY_THRESHOLD_PERCENT,
)
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.notification_service import NotificationService


def _to_utc(value: Any) -> datetime | None:
    """Convert a timezone-aware datetime or ISO string to UTC."""
    if isinstance(value, str):
        try:
            value = datetime.fromisoformat(value)
        except ValueError:
            return None
    if not isinstance(value, datetime):
        return None
    if value.tzinfo is None or value.utcoffset() is None:
        return None
    return value.astimezone(UTC)


class TelemetryNotificationEvaluator:
    """Detect low-battery threshold crossings and vehicle unlock transitions."""

    def __init__(
        self,
        notification_service: NotificationService,
        low_battery_threshold: float = LOW_BATTERY_THRESHOLD_PERCENT,
        rearm_threshold: float = LOW_BATTERY_REARM_PERCENT,
    ) -> None:
        self.notification_service = notification_service
        self.low_battery_threshold = low_battery_threshold
        self.rearm_threshold = rearm_threshold
        self._low_battery_disarmed: set[str] = set()
        self._low_battery_in_progress: dict[str, bool] = {}
        self._pending_low_battery: dict[str, TelemetryPayload] = {}
        self._vehicle_thresholds: dict[str, float] = {}
        self._lock = Lock()

    def set_vehicle_threshold(self, vehicle_id: str, threshold: float | None) -> None:
        """Set or clear a per-vehicle low-battery alert threshold override."""
        with self._lock:
            if threshold is None:
                self._vehicle_thresholds.pop(vehicle_id, None)
            elif 0 < threshold < 100:
                self._vehicle_thresholds[vehicle_id] = float(threshold)

    def evaluate(
        self,
        previous: dict[str, Any] | None,
        current: TelemetryPayload,
    ) -> None:
        """Evaluate telemetry state changes and emit qualifying notifications."""
        if previous is not None:
            prev_ts = _to_utc(previous.get("timestamp"))
            curr_ts = _to_utc(current.timestamp)
            if prev_ts is None or curr_ts is None or curr_ts <= prev_ts:
                return

        self._evaluate_low_battery(previous, current)
        self._evaluate_unlock(previous, current)

    def _evaluate_low_battery(
        self,
        previous: dict[str, Any] | None,
        current: TelemetryPayload,
    ) -> None:
        vehicle_id = current.vehicle_id
        battery = current.battery_percentage

        with self._lock:
            threshold = self._vehicle_thresholds.get(vehicle_id, self.low_battery_threshold)
            rearm = (
                min(100.0, max(self.rearm_threshold, threshold + 5.0))
                if vehicle_id in self._vehicle_thresholds
                else self.rearm_threshold
            )
            if battery > rearm:
                self._low_battery_disarmed.discard(vehicle_id)
                self._pending_low_battery.pop(vehicle_id, None)
                if vehicle_id in self._low_battery_in_progress:
                    self._low_battery_in_progress[vehicle_id] = False
                return

            if vehicle_id in self._low_battery_disarmed:
                return

            prev_battery = (
                previous.get("battery_percentage") if previous is not None else None
            )
            crossed_below = (
                (prev_battery is None and battery <= threshold)
                or (
                    prev_battery is not None
                    and prev_battery > threshold
                    and battery <= threshold
                )
            )
            if not crossed_below:
                return

            if vehicle_id in self._low_battery_in_progress:
                if not self._low_battery_in_progress[vehicle_id]:
                    self._pending_low_battery[vehicle_id] = current
                    self._low_battery_in_progress[vehicle_id] = True
                return

            self._low_battery_in_progress[vehicle_id] = True

        payload: TelemetryPayload | None = current
        first_error: Exception | None = None
        reservation_active = True
        try:
            while payload is not None:
                try:
                    self.notification_service.notify_vehicle_event(
                        vehicle_id=vehicle_id,
                        event_type=NotificationEventType.BATTERY_LOW,
                        message=(
                            f"Battery dropped to {payload.battery_percentage:.0f}% "
                            f"(below {threshold:.0f}% threshold)."
                        ),
                        dedup_key=(
                            f"battery_low:{vehicle_id}:{payload.timestamp.isoformat()}"
                        ),
                        created_at=payload.timestamp,
                        metadata={"battery_percentage": payload.battery_percentage},
                    )
                    succeeded = True
                except Exception as exc:  # noqa: BLE001 - drained and re-raised below
                    if first_error is None:
                        first_error = exc
                    succeeded = False

                with self._lock:
                    payload = self._pending_low_battery.pop(vehicle_id, None)
                    if payload is None:
                        should_disarm = self._low_battery_in_progress.pop(
                            vehicle_id, False
                        )
                        if succeeded and should_disarm:
                            self._low_battery_disarmed.add(vehicle_id)
                        reservation_active = False
        finally:
            if reservation_active:
                with self._lock:
                    self._low_battery_in_progress.pop(vehicle_id, None)

        if first_error is not None:
            raise first_error

    def _evaluate_unlock(
        self,
        previous: dict[str, Any] | None,
        current: TelemetryPayload,
    ) -> None:
        if previous is None:
            return

        if previous.get("is_locked") is True and current.is_locked is False:
            self.notification_service.notify_vehicle_event(
                vehicle_id=current.vehicle_id,
                event_type=NotificationEventType.VEHICLE_UNLOCKED,
                message=f"Vehicle {current.vehicle_id} was unlocked.",
                dedup_key=(
                    f"vehicle_unlocked:{current.vehicle_id}:"
                    f"{current.timestamp.isoformat()}"
                ),
                created_at=current.timestamp,
            )
