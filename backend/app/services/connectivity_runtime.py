import logging
from collections.abc import Callable
from datetime import UTC, datetime

from backend.app.repositories.connectivity_repository import ConnectivityRepository
from backend.app.services.connectivity_monitor import ConnectivityMonitor
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityService,
    ConnectivityTransition,
)
from backend.app.services.notification_service import NotificationService
from pymongo.database import Database

logger = logging.getLogger(__name__)


def create_connectivity_callbacks(
    notification_service: NotificationService,
    on_connectivity_changed: Callable[[ConnectivityResult], None] | None = None,
) -> tuple[
    Callable[[ConnectivityResult], None],
    Callable[[ConnectivityResult], None],
]:
    """Build safe notification callbacks for genuine connectivity transitions."""

    def _emit_ws(result: ConnectivityResult) -> None:
        if on_connectivity_changed is None:
            return
        try:
            on_connectivity_changed(result)
        except Exception:
            logger.exception(
                "Failed to broadcast connectivity change for vehicle %s",
                result.vehicle_id,
            )

    def on_connectivity_lost(result: ConnectivityResult) -> None:
        if result.transition != ConnectivityTransition.BECAME_OFFLINE:
            return
        occurred_at = result.connectivity_changed_at or datetime.now(UTC)
        try:
            notification_service.notify_connectivity_lost(
                vehicle_id=result.vehicle_id,
                occurred_at=occurred_at,
            )
        except Exception:
            logger.exception(
                "Failed to notify connectivity lost for vehicle %s",
                result.vehicle_id,
            )
        _emit_ws(result)

    def on_connectivity_restored(result: ConnectivityResult) -> None:
        if result.transition != ConnectivityTransition.RESTORED_ONLINE:
            return
        occurred_at = result.connectivity_changed_at or datetime.now(UTC)
        try:
            notification_service.notify_connectivity_restored(
                vehicle_id=result.vehicle_id,
                occurred_at=occurred_at,
            )
        except Exception:
            logger.exception(
                "Failed to notify connectivity restored for vehicle %s",
                result.vehicle_id,
            )
        _emit_ws(result)

    return on_connectivity_lost, on_connectivity_restored


def create_connectivity_runtime(
    database: Database,
    notification_service: NotificationService,
    on_connectivity_changed: Callable[[ConnectivityResult], None] | None = None,
) -> tuple[
    ConnectivityService,
    ConnectivityMonitor,
    Callable[[ConnectivityResult], None],
]:
    """Instantiate connectivity service, monitor, and restoration hook."""
    repository = ConnectivityRepository(database["vehicles"])
    service = ConnectivityService(repository)
    on_lost, on_restored = create_connectivity_callbacks(
        notification_service,
        on_connectivity_changed=on_connectivity_changed,
    )
    monitor = ConnectivityMonitor(service, on_connectivity_lost=on_lost)
    return service, monitor, on_restored
