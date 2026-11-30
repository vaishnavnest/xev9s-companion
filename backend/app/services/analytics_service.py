from datetime import UTC, date, datetime, time, timedelta
from uuid import uuid4

from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.trip_repository import TripRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.analytics import (
    AnalyticsPeriod,
    AnalyticsResponse,
    AnalyticsSummaryData,
    Meta,
    Period,
)
from backend.app.services.analytics_calculations import (
    build_summary,
    build_trend,
    resolve_period_and_granularity,
)


class AnalyticsService:
    """Coordinates vehicle access checks and driving/energy analytics aggregation."""

    def __init__(
        self,
        trip_repository: TripRepository,
        vehicle_repository: VehicleRepository,
    ) -> None:
        self.trip_repository = trip_repository
        self.vehicle_repository = vehicle_repository

    def _validate_vehicle_access(self, user_id: str, vehicle_id: str) -> str:
        """Validate vehicle existence, active status, and user association."""
        normalized_id = vehicle_id.strip()
        if not normalized_id:
            raise ValueError("Vehicle identifier cannot be empty")

        vehicle = self.vehicle_repository.get_vehicle_by_id(normalized_id)
        if vehicle is None or not vehicle.get("is_active", False):
            raise VehicleNotActiveError("Vehicle is not registered or active")

        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")

        return normalized_id

    def get_summary(
        self,
        user_id: str,
        vehicle_id: str,
        period: Period,
        from_date: date | None = None,
        to_date: date | None = None,
        request_id: str | None = None,
    ) -> AnalyticsResponse:
        """Compute driving and energy analytics for an associated vehicle."""
        normalized_id = self._validate_vehicle_access(user_id, vehicle_id)
        resolved_from, resolved_to, granularity = resolve_period_and_granularity(
            period=period,
            from_date=from_date,
            to_date=to_date,
        )

        start_boundary = datetime.combine(resolved_from, time.min, tzinfo=UTC)
        end_boundary = datetime.combine(
            resolved_to + timedelta(days=1), time.min, tzinfo=UTC
        )

        trips = self.trip_repository.list_completed_trips_in_range(
            vehicle_id=normalized_id,
            start_boundary=start_boundary,
            end_boundary=end_boundary,
        )

        return AnalyticsResponse(
            success=True,
            data=AnalyticsSummaryData(
                period=AnalyticsPeriod(
                    type=period,
                    from_date=resolved_from,
                    to_date=resolved_to,
                ),
                summary=build_summary(trips),
                trend=build_trend(trips, granularity),
            ),
            meta=Meta(
                request_id=request_id or uuid4().hex,
                timestamp=datetime.now(UTC),
            ),
            error=None,
        )
