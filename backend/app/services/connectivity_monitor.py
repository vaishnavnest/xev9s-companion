import asyncio
import logging
from collections.abc import Callable
from contextlib import suppress
from datetime import UTC, datetime

from pymongo.errors import PyMongoError

from backend.app.core.connectivity_config import (
    CONNECTIVITY_MONITOR_INTERVAL_SECONDS,
)
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityService,
    ConnectivityTransition,
)

logger = logging.getLogger(__name__)


class ConnectivityMonitor:
    """Periodically marks stale online vehicles offline in the background."""

    def __init__(
        self,
        connectivity_service: ConnectivityService,
        interval_seconds: float = CONNECTIVITY_MONITOR_INTERVAL_SECONDS,
        on_connectivity_lost: Callable[[ConnectivityResult], None] | None = None,
    ) -> None:
        if interval_seconds <= 0:
            raise ValueError("interval_seconds must be positive")
        self.connectivity_service = connectivity_service
        self.interval_seconds = interval_seconds
        self.on_connectivity_lost = on_connectivity_lost
        self._task: asyncio.Task[None] | None = None
        self._stop_event: asyncio.Event | None = None

    @property
    def is_running(self) -> bool:
        """Return True when the background monitor task is active."""
        return self._task is not None and not self._task.done()

    def start(self) -> None:
        """Start the background monitoring loop if not already running."""
        if self.is_running:
            return
        self._stop_event = asyncio.Event()
        self._task = asyncio.create_task(self._run_loop())

    async def stop(self) -> None:
        """Signal the monitoring loop to stop and wait for clean shutdown."""
        if self._stop_event is not None:
            self._stop_event.set()
        if self._task is not None:
            with suppress(asyncio.CancelledError):
                await self._task
            self._task = None
        self._stop_event = None

    def run_once(self, as_of: datetime | None = None) -> list[ConnectivityResult]:
        """Run one connectivity check cycle across stale online vehicles."""
        now = as_of or datetime.now(UTC)
        try:
            stale_vehicles = self.connectivity_service.get_stale_vehicles(as_of=now)
        except PyMongoError:
            logger.exception("Failed to query stale vehicles during monitor cycle")
            return []

        transitions: list[ConnectivityResult] = []
        for vehicle in stale_vehicles:
            vehicle_id = vehicle.get("vehicle_id")
            if not isinstance(vehicle_id, str) or not vehicle_id.strip():
                continue
            try:
                result = self.connectivity_service.mark_vehicle_offline(
                    vehicle_id, as_of=now
                )
            except Exception:
                logger.exception(
                    "Failed to evaluate offline transition for vehicle %s",
                    vehicle_id,
                )
                continue

            if (
                result is None
                or result.transition != ConnectivityTransition.BECAME_OFFLINE
            ):
                continue

            transitions.append(result)
            if self.on_connectivity_lost is not None:
                try:
                    self.on_connectivity_lost(result)
                except Exception:
                    logger.exception(
                        "Failed to emit connectivity_lost notification for %s",
                        vehicle_id,
                    )
        return transitions

    async def _run_loop(self) -> None:
        stop_event = self._stop_event
        if stop_event is None:
            return
        while not stop_event.is_set():
            await asyncio.to_thread(self.run_once)
            try:
                await asyncio.wait_for(
                    stop_event.wait(), timeout=self.interval_seconds
                )
            except TimeoutError:
                continue
