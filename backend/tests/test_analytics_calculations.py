
from datetime import UTC, date, datetime

import pytest
from backend.app.schemas.analytics import Granularity, Period
from backend.app.services.analytics_calculations import (
    build_trend,
    resolve_period_and_granularity,
)


@pytest.mark.parametrize(
    ("period", "expected_from", "expected_to", "granularity"),
    [
        (Period.DAY, date(2026, 11, 25), date(2026, 11, 25), Granularity.HOUR),
        (Period.WEEK, date(2026, 11, 19), date(2026, 11, 25), Granularity.DAY),
        (Period.MONTH, date(2026, 10, 27), date(2026, 11, 25), Granularity.DAY),
    ],
)
def test_standard_period_resolution(period, expected_from, expected_to, granularity):
    reference = datetime(2026, 11, 25, 14, 30, tzinfo=UTC)
    result = resolve_period_and_granularity(period, reference_now=reference)
    assert result == (expected_from, expected_to, granularity)


def test_custom_one_day_maps_to_hour():
    day = date(2026, 11, 20)
    assert resolve_period_and_granularity(
        Period.CUSTOM, from_date=day, to_date=day
    ) == (day, day, Granularity.HOUR)


@pytest.mark.parametrize(
    ("from_date", "to_date", "expected"),
    [
        (date(2026, 11, 1), date(2026, 11, 2), Granularity.DAY),
        (date(2026, 11, 1), date(2026, 12, 1), Granularity.DAY),
        (date(2026, 11, 1), date(2026, 12, 2), Granularity.WEEK),
    ],
)
def test_custom_range_granularity(from_date, to_date, expected):
    result = resolve_period_and_granularity(
        Period.CUSTOM, from_date=from_date, to_date=to_date
    )
    assert result == (from_date, to_date, expected)


@pytest.mark.parametrize(
    "dates",
    [
        {"to_date": date(2026, 11, 20)},
        {"from_date": date(2026, 11, 20)},
    ],
)
def test_custom_missing_date_raises(dates):
    with pytest.raises(ValueError, match="Both 'from' and 'to'"):
        resolve_period_and_granularity(Period.CUSTOM, **dates)


def test_custom_from_after_to_raises():
    with pytest.raises(ValueError, match="cannot be after"):
        resolve_period_and_granularity(
            Period.CUSTOM,
            from_date=date(2026, 11, 21),
            to_date=date(2026, 11, 20),
        )


@pytest.mark.parametrize("period", [Period.DAY, Period.WEEK, Period.MONTH])
def test_non_custom_period_rejects_date_params(period):
    with pytest.raises(ValueError, match="only allowed for CUSTOM"):
        resolve_period_and_granularity(
            period, from_date=date(2026, 11, 20)
        )


@pytest.mark.parametrize(
    ("granularity", "timestamps", "expected"),
    [
        (
            Granularity.HOUR,
            [
                datetime(2026, 11, 20, 15, tzinfo=UTC),
                datetime(2026, 11, 20, 9, tzinfo=UTC),
            ],
            ["2026-11-20T09:00:00Z", "2026-11-20T15:00:00Z"],
        ),
        (
            Granularity.DAY,
            [
                datetime(2026, 11, 22, 10, tzinfo=UTC),
                datetime(2026, 11, 20, 10, tzinfo=UTC),
            ],
            ["2026-11-20", "2026-11-22"],
        ),
        (
            Granularity.WEEK,
            [
                datetime(2026, 11, 25, 10, tzinfo=UTC),
                datetime(2026, 11, 10, 10, tzinfo=UTC),
            ],
            ["2026-11-09", "2026-11-23"],
        ),
    ],
)
def test_build_trend_sorts_reverse_chronological_input(
    granularity, timestamps, expected
):
    trips = [
        {
            "trip_id": f"trip_{index}",
            "started_at": timestamp,
            "distance_km": 10.0,
            "energy_consumed_kwh": 2.0,
        }
        for index, timestamp in enumerate(timestamps)
    ]
    trend = build_trend(trips, granularity)
    assert [point.date for point in trend.points] == expected
