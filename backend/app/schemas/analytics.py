from datetime import date, datetime
from enum import Enum

from pydantic import BaseModel, ConfigDict, Field


class Period(str, Enum):
    """Supported analytics query period options."""

    DAY = "DAY"
    WEEK = "WEEK"
    MONTH = "MONTH"
    CUSTOM = "CUSTOM"


class Granularity(str, Enum):
    """Supported analytics trend bucket granularities."""

    HOUR = "HOUR"
    DAY = "DAY"
    WEEK = "WEEK"


class Meta(BaseModel):
    """Response metadata matching the OpenAPI envelope contract."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    request_id: str = Field(alias="requestId")
    timestamp: datetime


class AnalyticsPeriod(BaseModel):
    """Resolved inclusive calendar date range for analytics."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    type: Period
    from_date: date = Field(alias="from")
    to_date: date = Field(alias="to")


class AnalyticsSummary(BaseModel):
    """Aggregated driving and energy summary metrics."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    total_distance_km: float | None = Field(default=None, alias="totalDistanceKm")
    trip_count: int = Field(alias="tripCount", ge=0)
    total_driving_time_seconds: int | None = Field(
        default=None, alias="totalDrivingTimeSeconds"
    )
    average_speed_kmh: float | None = Field(default=None, alias="averageSpeedKmh")
    total_energy_kwh: float | None = Field(default=None, alias="totalEnergyKwh")
    efficiency_kwh_per_100_km: float | None = Field(
        default=None, alias="efficiencyKwhPer100Km"
    )


class AnalyticsTrendPoint(BaseModel):
    """Single time-bucket point in the analytics trend series."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    date: str
    energy_kwh: float | None = Field(default=None, alias="energyKwh")
    distance_km: float | None = Field(default=None, alias="distanceKm")
    trip_ids: list[str] = Field(default_factory=list, alias="tripIds")


class AnalyticsTrend(BaseModel):
    """Time-series trend breakdown for completed trips."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    granularity: Granularity
    points: list[AnalyticsTrendPoint] = Field(default_factory=list)


class AnalyticsSummaryData(BaseModel):
    """Payload wrapped inside the AnalyticsResponse data field."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    period: AnalyticsPeriod
    summary: AnalyticsSummary
    trend: AnalyticsTrend


class AnalyticsResponse(BaseModel):
    """OpenAPI envelope response for GET /vehicles/{vehicleId}/analytics/summary."""

    model_config = ConfigDict(populate_by_name=True, serialize_by_alias=True)

    success: bool = True
    data: AnalyticsSummaryData
    meta: Meta
    error: dict | None = None
