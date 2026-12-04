import logging
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.repositories.telemetry_repository import (
    TelemetryRepository,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_repository_helpers import _extract_connectivity
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityService,
    ConnectivityTransition,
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
    ):
        self.telemetry_repository = telemetry_repository
        self.vehicle_repository = vehicle_repository
        self.trip_service = trip_service
        self.on_telemetry_ingested = on_telemetry_ingested
        self.connectivity_service = connectivity_service
        self.on_connectivity_restored = on_connectivity_restored

    def ingest_telemetry(self, telemetry: TelemetryPayload) -> dict:
        """Validate vehicle status and persist incoming telemetry."""

        vehicle_id = telemetry.vehicle_id.strip()

        if not vehicle_id:
            raise ValueError("Vehicle identifier cannot be empty")

        vehicle = self.vehicle_repository.get_active_vehicle_by_id(vehicle_id)

        if vehicle is None:
            raise VehicleNotActiveError("Vehicle is not registered or active")

        normalized_telemetry = telemetry.model_copy(update={"vehicle_id": vehicle_id})

        previous = self.telemetry_repository.get_latest_telemetry(vehicle_id)
        raw_odometer_km = getattr(normalized_telemetry, "odometer_km", None)
        if (
            isinstance(previous, dict)
            and isinstance(raw_odometer_km, (int, float))
            and not isinstance(raw_odometer_km, bool)
        ):
            prev_odo = previous.get("odometer_km")
            if isinstance(prev_odo, (int, float)) and not isinstance(prev_odo, bool):
                prev_raw = previous.get("raw_odometer_km")
                if not isinstance(prev_raw, (int, float)) or isinstance(prev_raw, bool):
                    prev_raw = prev_odo
                if raw_odometer_km < prev_odo or raw_odometer_km < prev_raw:
                    delta = (
                        raw_odometer_km - prev_raw
                        if raw_odometer_km >= prev_raw
                        else 0.0
                    )
                    adjusted_odometer = round(float(prev_odo) + delta, 4)
                    normalized_telemetry = normalized_telemetry.model_copy(
                        update={"odometer_km": adjusted_odometer}
                    )

        if (
            isinstance(raw_odometer_km, (int, float))
            and not isinstance(raw_odometer_km, bool)
            and raw_odometer_km != normalized_telemetry.odometer_km
        ):
            saved = self.telemetry_repository.save_telemetry(
                normalized_telemetry,
                raw_odometer_km=raw_odometer_km,
            )
        else:
            saved = self.telemetry_repository.save_telemetry(normalized_telemetry)

        if self.connectivity_service is not None:
            received_at = (
                saved.get("received_at") if isinstance(saved, dict) else None
            )
            if not isinstance(received_at, datetime):
                raise ValueError(
                    "Persisted telemetry is missing a valid received_at timestamp"
                )
            try:
                conn_result = self.connectivity_service.process_communication(
                    vehicle_id, received_at
                )
            except Exception:
                logger.exception(
                    "Connectivity processing failed for vehicle %s",
                    vehicle_id,
                )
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
                        "Connectivity restored callback failed for vehicle %s",
                        vehicle_id,
                    )
            if isinstance(conn_result, ConnectivityResult):
                saved = {
                    **saved,
                    "connectivity_status": conn_result.status.value,
                    "is_stale": conn_result.status != ConnectivityStatus.ONLINE,
                }

        if self.trip_service is not None and hasattr(
            self.trip_service, "process_telemetry"
        ):
            try:
                self.trip_service.process_telemetry(normalized_telemetry)
            except Exception:
                logger.exception(
                    "Trip processing failed for vehicle %s",
                    vehicle_id,
                )

        if self.on_telemetry_ingested is not None:
            try:
                self.on_telemetry_ingested(previous, normalized_telemetry)
            except Exception:
                logger.exception(
                    "Telemetry notification evaluation failed for vehicle %s",
                    vehicle_id,
                )

        return saved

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
        return self._attach_connectivity(normalized_vehicle_id, latest)

    def _attach_connectivity(self, vehicle_id: str, telemetry: dict) -> dict:
        conn_doc = (
            self.connectivity_service.get_vehicle_connectivity(vehicle_id)
            if self.connectivity_service is not None
            else self.vehicle_repository.get_active_vehicle_by_id(vehicle_id)
        )
        if self.connectivity_service is None and not isinstance(conn_doc, dict):
            return telemetry
        connectivity = _extract_connectivity(conn_doc or {}, datetime.now(UTC))
        return {
            **telemetry,
            "connectivity_status": connectivity["connectivity_status"],
            "is_stale": connectivity["is_stale"],
        }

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
