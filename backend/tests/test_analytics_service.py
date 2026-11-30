
from datetime import UTC, date, datetime, timedelta, timezone
from unittest.mock import MagicMock

import pytest
from backend.app.core.exceptions import VehicleAccessDeniedError, VehicleNotActiveError
from backend.app.schemas.analytics import Granularity, Period
from backend.app.services.analytics_service import AnalyticsService


@pytest.fixture
def analytics_deps():
    trip_repo, vehicle_repo = MagicMock(), MagicMock()
    vehicle_repo.get_vehicle_by_id.return_value = {"vehicle_id": "XEV-001", "is_active": True}
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    return AnalyticsService(trip_repo, vehicle_repo), trip_repo, vehicle_repo


def _trip(trip_id, started_at, distance=20.0, duration=1800, energy=3.6):
    return {
        "trip_id": trip_id,
        "started_at": started_at,
        "distance_km": distance,
        "duration_seconds": duration,
        "energy_consumed_kwh": energy,
    }


def _summary(service, period=Period.DAY, from_date=None, to_date=None):
    return service.get_summary("user-1", "XEV-001", period, from_date, to_date)


def test_get_summary_multiple_trips_and_utc_boundaries(analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = [
        _trip("trp_1", datetime(2026, 11, 20, tzinfo=UTC)),
        _trip("trp_2", datetime(2026, 11, 21, 23, 59, 59, tzinfo=UTC), 25, 1800, 4.5),
    ]
    result = service.get_summary("user-1", "XEV-001", Period.CUSTOM,
                                  date(2026, 11, 20), date(2026, 11, 21), "req-123")
    repo.list_completed_trips_in_range.assert_called_once_with(
        vehicle_id="XEV-001", start_boundary=datetime(2026, 11, 20, tzinfo=UTC),
        end_boundary=datetime(2026, 11, 22, tzinfo=UTC))
    summary = result.data.summary
    assert result.success and result.meta.request_id == "req-123"
    assert (summary.trip_count, summary.total_distance_km,
            summary.total_driving_time_seconds, summary.average_speed_kmh,
            summary.total_energy_kwh, summary.efficiency_kwh_per_100_km) == (
                2, 45.0, 3600, 45.0, 8.1, 18.0)
    assert [point.date for point in result.data.trend.points] == ["2026-11-20", "2026-11-21"]
    assert [point.trip_ids for point in result.data.trend.points] == [["trp_1"], ["trp_2"]]


def test_no_trips_returns_null_metrics(analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = []
    result = _summary(service)
    summary = result.data.summary
    assert summary.trip_count == 0
    assert all(value is None for value in (
        summary.total_distance_km, summary.total_driving_time_seconds,
        summary.average_speed_kmh, summary.total_energy_kwh,
        summary.efficiency_kwh_per_100_km))
    assert result.data.trend.points == []


def test_missing_distance_and_energy_return_null(analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = [
        _trip("trp_1", datetime(2026, 11, 20, 10, tzinfo=UTC), None, 600, None)]
    summary = _summary(service, Period.CUSTOM, date(2026, 11, 20),
                       date(2026, 11, 20)).data.summary
    assert (summary.trip_count, summary.total_distance_km,
            summary.total_driving_time_seconds, summary.average_speed_kmh,
            summary.total_energy_kwh, summary.efficiency_kwh_per_100_km) == (
                1, None, 600, None, None, None)


def test_zero_distance_and_duration_do_not_divide_by_zero(analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = [
        _trip("trp_zero", datetime(2026, 11, 20, 10, tzinfo=UTC), 0, 0, 0.5)]
    summary = _summary(service, Period.CUSTOM, date(2026, 11, 20),
                       date(2026, 11, 20)).data.summary
    assert (summary.total_distance_km, summary.total_driving_time_seconds) == (0, 0)
    assert (summary.average_speed_kmh, summary.efficiency_kwh_per_100_km) == (None, None)


def test_offset_timestamp_is_normalized_to_utc_trend_date(analytics_deps):
    service, repo, _ = analytics_deps
    ist = timezone(timedelta(hours=5, minutes=30))
    repo.list_completed_trips_in_range.return_value = [
        _trip("trp_ist", datetime(2026, 11, 21, 1, tzinfo=ist), 10, 600, 2)]
    result = _summary(service, Period.CUSTOM, date(2026, 11, 20), date(2026, 11, 21))
    assert result.data.trend.points[0].date == "2026-11-20"


def test_hourly_and_weekly_trend_aggregation(analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = [
        _trip("trp_a", datetime(2026, 11, 20, 8, 15, tzinfo=UTC), 10, 600, 1.5),
        _trip("trp_b", datetime(2026, 11, 20, 8, 45, tzinfo=UTC), 5, 300, 0.75)]
    hourly = _summary(service, Period.CUSTOM, date(2026, 11, 20),
                      date(2026, 11, 20)).data.trend
    assert hourly.granularity == Granularity.HOUR
    assert len(hourly.points) == 1
    assert (hourly.points[0].date, hourly.points[0].distance_km,
            hourly.points[0].energy_kwh, hourly.points[0].trip_ids) == (
                "2026-11-20T08:00:00Z", 15.0, 2.25, ["trp_a", "trp_b"])
    weekly = _summary(service, Period.CUSTOM, date(2026, 10, 1),
                      date(2026, 11, 30)).data.trend
    assert weekly.granularity == Granularity.WEEK
    assert weekly.points[0].date == "2026-11-16"


def test_access_denied_inactive_and_missing_vehicle(analytics_deps):
    service, trip_repo, vehicle_repo = analytics_deps
    vehicle_repo.is_vehicle_associated_with_user.return_value = False
    with pytest.raises(VehicleAccessDeniedError):
        _summary(service)
    vehicle_repo.is_vehicle_associated_with_user.assert_called_once_with("user-1", "XEV-001")
    trip_repo.list_completed_trips_in_range.assert_not_called()
    vehicle_repo.is_vehicle_associated_with_user.return_value = True
    for vehicle in ({"vehicle_id": "XEV-001", "is_active": False}, None):
        vehicle_repo.get_vehicle_by_id.return_value = vehicle
        with pytest.raises(VehicleNotActiveError):
            _summary(service)
    trip_repo.list_completed_trips_in_range.assert_not_called()


@pytest.mark.parametrize(
    ("trips", "expected_duration", "expected_speed"),
    [
        ([_trip("trp_1", datetime(2026, 11, 20, 10, tzinfo=UTC), 20, None, 4)], None, None),
        ([
            _trip("trp_1", datetime(2026, 11, 20, 10, tzinfo=UTC), 20, 1800, 3),
            _trip("trp_2", datetime(2026, 11, 20, 12, tzinfo=UTC), 10, None, 1.5),
        ], 1800, 60.0),
    ],
)
def test_missing_durations(trips, expected_duration, expected_speed, analytics_deps):
    service, repo, _ = analytics_deps
    repo.list_completed_trips_in_range.return_value = trips
    summary = _summary(service).data.summary
    assert summary.total_driving_time_seconds == expected_duration
    assert summary.average_speed_kmh == expected_speed
