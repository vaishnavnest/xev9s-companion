from collections import defaultdict
from datetime import UTC, date, datetime, timedelta

from backend.app.schemas.analytics import (
    AnalyticsSummary,
    AnalyticsTrend,
    AnalyticsTrendPoint,
    Granularity,
    Period,
)
from backend.app.services.trip_calculations import normalize_utc_datetime


def validate_period_dates(
    period: Period,
    from_date: date | None,
    to_date: date | None,
) -> None:
    """Validate date query parameters against the selected period."""
    if period == Period.CUSTOM:
        if from_date is None or to_date is None:
            raise ValueError(
                "Both 'from' and 'to' dates are required for CUSTOM period"
            )
        if from_date > to_date:
            raise ValueError("'from' date cannot be after 'to' date")
        return

    if from_date is not None or to_date is not None:
        raise ValueError(
            "'from' and 'to' parameters are only allowed for CUSTOM period"
        )


def resolve_period_and_granularity(
    period: Period,
    from_date: date | None = None,
    to_date: date | None = None,
    reference_now: datetime | None = None,
) -> tuple[date, date, Granularity]:
    """Resolve inclusive UTC calendar dates and trend granularity for a period.

    Granularity mapping:
    - DAY -> HOUR
    - WEEK -> DAY
    - MONTH -> DAY
    - CUSTOM: 1 day -> HOUR, 2-31 days -> DAY, >31 days -> WEEK
    """
    validate_period_dates(period, from_date, to_date)
    now_utc = normalize_utc_datetime(reference_now or datetime.now(UTC))
    today = now_utc.date()

    if period == Period.DAY:
        return today, today, Granularity.HOUR
    if period == Period.WEEK:
        return today - timedelta(days=6), today, Granularity.DAY
    if period == Period.MONTH:
        return today - timedelta(days=29), today, Granularity.DAY

    assert from_date is not None and to_date is not None
    inclusive_days = (to_date - from_date).days + 1
    if inclusive_days == 1:
        granularity = Granularity.HOUR
    elif inclusive_days <= 31:
        granularity = Granularity.DAY
    else:
        granularity = Granularity.WEEK

    return from_date, to_date, granularity


def utc_bucket_key(started_at: datetime | str, granularity: Granularity) -> str:
    """Format a trip start timestamp into its UTC trend bucket key."""
    parsed = (
        datetime.fromisoformat(started_at)
        if isinstance(started_at, str)
        else started_at
    )
    utc_dt = normalize_utc_datetime(parsed)
    if granularity == Granularity.HOUR:
        return utc_dt.strftime("%Y-%m-%dT%H:00:00Z")
    if granularity == Granularity.WEEK:
        week_start = utc_dt.date() - timedelta(days=utc_dt.weekday())
        return week_start.isoformat()
    return utc_dt.strftime("%Y-%m-%d")


def sum_valid(values: list[float | None], precision: int = 2) -> float | None:
    """Sum non-null numeric values, returning None if no valid values exist."""
    valid = [v for v in values if v is not None]
    return round(sum(valid), precision) if valid else None


def build_summary(trips: list[dict]) -> AnalyticsSummary:
    """Compute summary metrics from completed trips with strict null handling."""
    if not trips:
        return AnalyticsSummary(trip_count=0)

    total_distance = sum_valid([t.get("distance_km") for t in trips])
    durations = [
        t["duration_seconds"]
        for t in trips
        if t.get("duration_seconds") is not None
    ]
    total_duration = sum(durations) if durations else None
    total_energy = sum_valid([t.get("energy_consumed_kwh") for t in trips])

    avg_speed: float | None = None
    if (
        total_distance is not None
        and total_duration is not None
        and total_duration > 0
    ):
        avg_speed = round((total_distance / total_duration) * 3600, 1)

    efficiency: float | None = None
    if (
        total_energy is not None
        and total_distance is not None
        and total_distance > 0
    ):
        efficiency = round((total_energy / total_distance) * 100, 2)

    return AnalyticsSummary(
        total_distance_km=total_distance,
        trip_count=len(trips),
        total_driving_time_seconds=total_duration,
        average_speed_kmh=avg_speed,
        total_energy_kwh=total_energy,
        efficiency_kwh_per_100_km=efficiency,
    )


def build_trend(trips: list[dict], granularity: Granularity) -> AnalyticsTrend:
    """Group completed trips into chronological UTC trend buckets."""
    buckets: dict[str, list[dict]] = defaultdict(list)
    for trip in trips:
        key = utc_bucket_key(trip["started_at"], granularity)
        buckets[key].append(trip)

    points = [
        AnalyticsTrendPoint(
            date=bucket_key,
            energy_kwh=sum_valid(
                [t.get("energy_consumed_kwh") for t in buckets[bucket_key]]
            ),
            distance_km=sum_valid(
                [t.get("distance_km") for t in buckets[bucket_key]]
            ),
            trip_ids=[t["trip_id"] for t in buckets[bucket_key]],
        )
        for bucket_key in sorted(buckets.keys())
    ]
    return AnalyticsTrend(granularity=granularity, points=points)
