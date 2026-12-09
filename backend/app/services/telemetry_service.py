import logging
import time
from collections.abc import Callable
from datetime import datetime
from typing import Any

from backend.app.core.exceptions import VehicleAccessDeniedError, VehicleNotActiveError
from backend.app.core.metrics import record_telemetry_metrics
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_state_repository import (
    VehicleStateRepository,
)
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityService,
    ConnectivityTransition,
)
from backend.app.services.telemetry_ingestion_helpers import (
    attach_connectivity,
    guard_non_monotonic_odometer,
    save_telemetry_record,
    sync_vehicle_state_from_telemetry,
    validate_telemetry_state_hash,
)

logger = logging.getLogger(__name__)


class TelemetryService:
    """Implements telemetry ingestion and retrieval operations."""

    def __init__(
        self,
        telemetry_repository: TelemetryRepository,
        vehicle_repository: VehicleRepository,
        trip_service: object | None = None,
        on_telemetry_ingested: (
            Callable[[dict[str, Any] | None, TelemetryPayload], None] | None
        ) = None,
        connectivity_service: ConnectivityService | None = None,
        on_connectivity_restored: (
            Callable[[ConnectivityResult], None] | None
        ) = None,
        vehicle_state_repository: VehicleStateRepository | None = None,
    ):
        self.telemetry_repository = telemetry_repository
        self.vehicle_repository = vehicle_repository
        self.trip_service = trip_service
        self.on_telemetry_ingested = on_telemetry_ingested
        self.connectivity_service = connectivity_service
        self.on_connectivity_restored = on_connectivity_restored
        self.vehicle_state_repository = vehicle_state_repository

    def ingest_telemetry(self, telemetry: TelemetryPayload) -> dict:
        """Validate vehicle status and persist incoming telemetry."""
        return self.ingest_telemetry_event(telemetry)["telemetry"]

    def ingest_telemetry_event(self, telemetry: TelemetryPayload) -> dict[str, Any]:
        """Persist telemetry idempotently and update latest vehicle state if newer."""
        t0 = time.perf_counter()
        vehicle_id = telemetry.vehicle_id.strip()
        if not vehicle_id:
            raise ValueError("Vehicle identifier cannot be empty")

        if self.vehicle_repository.get_active_vehicle_by_id(vehicle_id) is None:
            raise VehicleNotActiveError("Vehicle is not registered or active")

        normalized = telemetry.model_copy(update={"vehicle_id": vehicle_id})
        validate_telemetry_state_hash(normalized)
        previous, adjusted, raw_odo = guard_non_monotonic_odometer(
            self.telemetry_repository, vehicle_id, normalized
        )
        saved, created = save_telemetry_record(
            self.telemetry_repository, adjusted, raw_odo
        )
        if not created:
            return {"telemetry": saved, "duplicate": True, "state_status": None}

        state_status = (
            sync_vehicle_state_from_telemetry(self.vehicle_state_repository, adjusted)
            if self.vehicle_state_repository is not None
            else None
        )

        saved = self._process_connectivity(vehicle_id, saved)
        self._process_side_effects(vehicle_id, previous, adjusted)
        record_telemetry_metrics(previous, adjusted, time.perf_counter() - t0)
        return {"telemetry": saved, "duplicate": False, "state_status": state_status}

    def _process_connectivity(self, vehicle_id: str, saved: dict) -> dict:
        if self.connectivity_service is None:
            return saved
        received_at = saved.get("received_at") if isinstance(saved, dict) else None
        if received_at is None or type(received_at) is not datetime:
            raise ValueError(
                "Persisted telemetry is missing a valid received_at timestamp"
            )
        try:
            conn_result = self.connectivity_service.process_communication(
                vehicle_id, received_at
            )
        except Exception:
            logger.exception("Connectivity processing failed for vehicle %s", vehicle_id)
            raise
        if (
            self.on_connectivity_restored is not None
            and conn_result is not None
            and conn_result.transition == ConnectivityTransition.RESTORED_ONLINE
        ):
            try:
                self.on_connectivity_restored(conn_result)
            except Exception:
                logger.exception(
                    "Connectivity restored callback failed for vehicle %s", vehicle_id
                )
        if isinstance(conn_result, ConnectivityResult):
            return {
                **saved,
                "connectivity_status": conn_result.status.value,
                "is_stale": conn_result.status != ConnectivityStatus.ONLINE,
            }
        return saved

    def _process_side_effects(
        self,
        vehicle_id: str,
        previous: dict | None,
        telemetry: TelemetryPayload,
    ) -> None:
        if self.trip_service is not None and hasattr(
            self.trip_service, "process_telemetry"
        ):
            try:
                self.trip_service.process_telemetry(telemetry)
            except Exception:
                logger.exception("Trip processing failed for vehicle %s", vehicle_id)
        if self.on_telemetry_ingested is not None:
            try:
                self.on_telemetry_ingested(previous, telemetry)
            except Exception:
                logger.exception(
                    "Telemetry notification evaluation failed for vehicle %s",
                    vehicle_id,
                )

    def get_latest_telemetry(self, user_id: str, vehicle_id: str) -> dict | None:
        """Retrieve latest telemetry after verifying vehicle ownership."""
        normalized_vehicle_id = vehicle_id.strip()
        if not normalized_vehicle_id:
            raise ValueError("Vehicle identifier cannot be empty")
        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_vehicle_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")
        latest = self.telemetry_repository.get_latest_telemetry(normalized_vehicle_id)
        if latest is None:
            return None
        return attach_connectivity(
            normalized_vehicle_id,
            latest,
            self.connectivity_service,
            self.vehicle_repository,
        )

    def get_telemetry_history(
        self,
        user_id: str,
        vehicle_id: str,
        start_time: datetime,
        end_time: datetime,
        limit: int = 100,
    ) -> list[dict]:
        """Retrieve historical telemetry after verifying ownership."""
        normalized_vehicle_id = vehicle_id.strip()
        if not normalized_vehicle_id:
            raise ValueError("Vehicle identifier cannot be empty")
        if start_time > end_time:
            raise ValueError("Start time must be before end time")
        if not 1 <= limit <= 1000:
            raise ValueError("Limit must be between 1 and 1000")
        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_vehicle_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")
        return self.telemetry_repository.get_telemetry_history(
            normalized_vehicle_id, start_time, end_time, limit
        )
