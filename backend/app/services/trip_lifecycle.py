import logging
from collections.abc import Callable
from datetime import datetime

from backend.app.core.exceptions import TripAlreadyActiveError
from backend.app.core.trip_config import (
    DEFAULT_BATTERY_CAPACITY_KWH,
    TRIP_END_STATE,
    TRIP_START_STATE,
)
from backend.app.models.trip import create_route_point_document
from backend.app.repositories.trip_repository import TripRepository
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.geocoding_service import GeocodingService
from backend.app.services.trip_calculations import (
    calculate_average_speed,
    calculate_distance,
    calculate_duration,
    calculate_energy_consumed,
    normalize_utc_datetime,
    resolve_location_description,
)

logger = logging.getLogger(__name__)


class TripLifecycleManager:
    """Manages trip detection, in-transit updates, and completion."""

    def __init__(
        self,
        trip_repository: TripRepository,
        on_trip_completed: Callable[[dict], None] | None = None,
        battery_capacity_kwh: float = DEFAULT_BATTERY_CAPACITY_KWH,
        geocoding_service: GeocodingService | None = None,
    ) -> None:
        self.trip_repository = trip_repository
        self.on_trip_completed = on_trip_completed
        self.battery_capacity_kwh = battery_capacity_kwh
        self.geocoding_service = geocoding_service

    def process_telemetry(self, telemetry: TelemetryPayload) -> dict | None:
        """Process incoming vehicle telemetry to detect or advance trips."""
        state = telemetry.operating_state

        if state == TRIP_START_STATE:
            return self._handle_driving_telemetry(telemetry)

        if state in {TRIP_END_STATE, "charging", "interrupted"}:
            return self._handle_parked_telemetry(telemetry)

        return None

    def _handle_driving_telemetry(self, telemetry: TelemetryPayload) -> dict:
        """Create a new trip or associate telemetry with an existing active trip."""
        active_trip = self.trip_repository.get_active_trip(telemetry.vehicle_id)

        if active_trip is None:
            try:
                start_desc = resolve_location_description(
                    self.geocoding_service, telemetry.latitude, telemetry.longitude
                )
                trip = (
                    self.trip_repository.create_trip(telemetry, start_description=start_desc)
                    if start_desc is not None
                    else self.trip_repository.create_trip(telemetry)
                )
                logger.info("Started trip %s for vehicle %s", trip["trip_id"], telemetry.vehicle_id)
                return trip
            except TripAlreadyActiveError:
                active_trip = self.trip_repository.get_active_trip(telemetry.vehicle_id)
                if active_trip is not None:
                    return self._append_route_sample(active_trip, telemetry)
                raise

        return self._append_route_sample(active_trip, telemetry)

    def _append_route_sample(
        self,
        active_trip: dict,
        telemetry: TelemetryPayload,
    ) -> dict:
        """Record GPS and speed telemetry samples for an active trip."""
        trip_id = active_trip["trip_id"]

        if telemetry.latitude is not None and telemetry.longitude is not None:
            point = create_route_point_document(
                latitude=telemetry.latitude,
                longitude=telemetry.longitude,
                timestamp=telemetry.timestamp,
                speed_kmh=telemetry.speed_kph,
            )
            self.trip_repository.append_route_point(
                trip_id=trip_id,
                point=point,
                telemetry_timestamp=telemetry.timestamp,
            )

        return active_trip

    def _handle_parked_telemetry(
        self,
        telemetry: TelemetryPayload,
    ) -> dict | None:
        """Complete an active trip upon vehicle parking."""
        active_trip = self.trip_repository.get_active_trip(telemetry.vehicle_id)
        if active_trip is None:
            return None

        trip_id = active_trip["trip_id"]
        started_at = active_trip["started_at"]
        start_odo = active_trip["start_odometer_km"]
        start_battery = active_trip["battery"]["start_percent"]

        # Ensure timezone compatibility for calculation
        ended_at = normalize_utc_datetime(telemetry.timestamp)
        if isinstance(started_at, str):
            started_at = datetime.fromisoformat(started_at)
        started_at = normalize_utc_datetime(started_at)

        if ended_at < started_at:
            logger.warning(
                "Ignoring out-of-order %s telemetry for active trip %s "
                "(ended_at=%s < started_at=%s)",
                telemetry.operating_state,
                trip_id,
                ended_at.isoformat(),
                started_at.isoformat(),
            )
            return None

        duration = calculate_duration(started_at, ended_at)
        try:
            distance: float | None = calculate_distance(start_odo, telemetry.odometer_km)
            avg_speed: float | None = calculate_average_speed(distance, duration)
        except ValueError:
            logger.warning(
                "Odometer reset or invalid distance for trip %s "
                "(start=%s, end=%s); finalizing trip without distance",
                trip_id,
                start_odo,
                telemetry.odometer_km,
            )
            distance = None
            avg_speed = None

        energy_kwh, is_estimated = calculate_energy_consumed(
            start_battery=start_battery,
            end_battery=telemetry.battery_percentage,
            battery_capacity_kwh=self.battery_capacity_kwh,
        )

        end_desc = resolve_location_description(
            self.geocoding_service, telemetry.latitude, telemetry.longitude
        )
        updates = {
            "ended_at": ended_at,
            "end_location": {
                "latitude": telemetry.latitude,
                "longitude": telemetry.longitude,
                "description": end_desc,
            },
            "end_odometer_km": telemetry.odometer_km,
            "battery.end_percent": telemetry.battery_percentage,
            "distance_km": distance,
            "duration_seconds": duration,
            "average_speed_kmh": avg_speed,
            "energy_consumed_kwh": energy_kwh,
            "energy_consumed_is_estimated": is_estimated,
        }

        if telemetry.latitude is not None and telemetry.longitude is not None:
            final_point = create_route_point_document(
                telemetry.latitude, telemetry.longitude, timestamp=ended_at, speed_kmh=telemetry.speed_kph
            )
            self.trip_repository.append_route_point(trip_id=trip_id, point=final_point, telemetry_timestamp=ended_at)

        completed_trip = self.trip_repository.complete_trip(trip_id, updates)

        if completed_trip is not None:
            logger.info("Completed trip %s for vehicle %s", trip_id, telemetry.vehicle_id)
            if self.on_trip_completed is not None:
                try:
                    self.on_trip_completed(completed_trip)
                except Exception:
                    logger.exception("Failed to dispatch trip.completed event")

        return completed_trip

    def abort_active_trip(self, vehicle_id: str) -> bool:
        """Abort any ongoing trip for a vehicle without completing it."""
        aborted = self.trip_repository.abort_active_trip(vehicle_id)
        if aborted:
            logger.info("Aborted ongoing trip for vehicle %s", vehicle_id)
        return aborted
