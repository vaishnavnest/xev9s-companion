import math
from datetime import UTC, datetime

from backend.app.core.exceptions import (
    HistoryRecordNotFoundError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.charging_event_repository import (
    ChargingEventRepository,
)
from backend.app.repositories.charging_session_repository import (
    ChargingSessionRepository,
)
from backend.app.repositories.command_repository import CommandRepository
from backend.app.repositories.history_query_helpers import parse_sort_spec
from backend.app.repositories.notification_repository import (
    NotificationRepository,
)
from backend.app.repositories.telemetry_repository import TelemetryRepository
from backend.app.repositories.trip_repository import TripRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.history import (
    HistoryCategory,
    HistoryDetailResponse,
    HistoryListResponse,
)
from backend.app.schemas.trip import Pagination
from backend.app.services.history_dispatch import (
    CATEGORY_SORT_CONFIG,
    DETAIL_MODEL_MAP,
    LIST_MODEL_MAP,
    fetch_category_detail,
    fetch_category_list,
)


def _normalize_utc(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("Filter timestamps must include a timezone")
    return value.astimezone(UTC)


class HistoryService:
    """Unified read-only service for historical vehicle data retrieval."""

    def __init__(
        self,
        vehicle_repository: VehicleRepository,
        telemetry_repository: TelemetryRepository,
        charging_session_repository: ChargingSessionRepository,
        trip_repository: TripRepository,
        command_repository: CommandRepository,
        notification_repository: NotificationRepository,
        charging_event_repository: ChargingEventRepository,
    ) -> None:
        self.vehicle_repository = vehicle_repository
        self.telemetry_repository = telemetry_repository
        self.charging_session_repository = charging_session_repository
        self.trip_repository = trip_repository
        self.command_repository = command_repository
        self.notification_repository = notification_repository
        self.charging_event_repository = charging_event_repository

    def _validate_access(self, user_id: str, vehicle_id: str) -> str:
        normalized_id = vehicle_id.strip()
        if not normalized_id:
            raise ValueError("Vehicle identifier cannot be empty")
        if self.vehicle_repository.get_vehicle_by_id(normalized_id) is None:
            raise VehicleNotActiveError("Vehicle is not registered")
        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id, normalized_id
        ):
            raise VehicleAccessDeniedError("You do not have access to this vehicle")
        return normalized_id

    def list_history(
        self,
        user_id: str,
        vehicle_id: str,
        category: HistoryCategory,
        from_time: datetime | None = None,
        to_time: datetime | None = None,
        sort: str | None = None,
        page: int = 1,
        page_size: int = 20,
    ) -> HistoryListResponse:
        """Retrieve paginated, filtered historical records for a vehicle."""
        normalized_id = self._validate_access(user_id, vehicle_id)
        if page < 1:
            raise ValueError("Page must be at least 1")
        if not 1 <= page_size <= 100:
            raise ValueError("Page size must be between 1 and 100")

        start_utc = _normalize_utc(from_time)
        end_utc = _normalize_utc(to_time)
        if start_utc is not None and end_utc is not None and start_utc > end_utc:
            raise ValueError("Start filter timestamp cannot be after end timestamp")

        default_sort, allowed, field_map = CATEGORY_SORT_CONFIG[category]
        effective_sort = sort if sort is not None else default_sort
        parse_sort_spec(effective_sort, allowed, field_map)

        items, total_items = fetch_category_list(
            category, user_id, normalized_id, page, page_size, effective_sort,
            start_utc, end_utc, self.telemetry_repository,
            self.charging_session_repository, self.trip_repository,
            self.command_repository, self.notification_repository,
            self.charging_event_repository,
        )
        total_pages = math.ceil(total_items / page_size) if total_items > 0 else 0
        schema_cls = LIST_MODEL_MAP[category]
        return HistoryListResponse(
            category=category,
            vehicle_id=normalized_id,
            records=[schema_cls.model_validate(item) for item in items],
            pagination=Pagination(
                page=page,
                page_size=page_size,
                total_items=total_items,
                total_pages=total_pages,
            ),
        )

    def get_history_detail(
        self,
        user_id: str,
        vehicle_id: str,
        category: HistoryCategory,
        record_id: str,
    ) -> HistoryDetailResponse:
        """Retrieve complete details for a single historical record."""
        normalized_id = self._validate_access(user_id, vehicle_id)
        normalized_record_id = record_id.strip()
        if not normalized_record_id:
            raise ValueError("Record identifier cannot be empty")

        doc = fetch_category_detail(
            category, user_id, normalized_id, normalized_record_id,
            self.telemetry_repository, self.charging_session_repository,
            self.trip_repository, self.command_repository,
            self.notification_repository, self.charging_event_repository,
        )
        if doc is None:
            raise HistoryRecordNotFoundError(
                f"{category.value} record {normalized_record_id} "
                f"not found for vehicle {normalized_id}"
            )
        schema_cls = DETAIL_MODEL_MAP[category]
        return HistoryDetailResponse(
            category=category,
            vehicle_id=normalized_id,
            record=schema_cls.model_validate(doc),
        )
