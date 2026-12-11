from datetime import UTC, datetime

from simulator.vehicle.charging_schedule import is_within_charging_schedule


def test_schedule_disabled_allows_charging_anytime():
    assert is_within_charging_schedule(
        datetime(2026, 12, 2, 12, 0, tzinfo=UTC),
        False,
        "22:00:00",
        "06:00:00",
        ["monday"],
        "UTC",
    )


def test_same_day_schedule_and_midnight_crossing():
    # Same-day window: Wednesday 09:00-17:00 UTC (2026-12-02 is Wednesday)
    assert is_within_charging_schedule(
        datetime(2026, 12, 2, 10, 0, tzinfo=UTC),
        True,
        "09:00:00",
        "17:00:00",
        ["wednesday"],
        "UTC",
    )
    assert not is_within_charging_schedule(
        datetime(2026, 12, 2, 17, 0, tzinfo=UTC),
        True,
        "09:00:00",
        "17:00:00",
        ["wednesday"],
        "UTC",
    )

    # Midnight-crossing: Monday 22:00 - Tuesday 06:00 Asia/Kolkata
    # 2026-11-30 is Monday. 22:30 IST = 17:00 UTC.
    assert is_within_charging_schedule(
        datetime(2026, 11, 30, 17, 0, tzinfo=UTC),
        True,
        "22:00:00",
        "06:00:00",
        ["monday"],
        "Asia/Kolkata",
    )
    # Tuesday 02:30 IST = 2026-11-30 21:00 UTC (still inside Monday's overnight window)
    assert is_within_charging_schedule(
        datetime(2026, 11, 30, 21, 0, tzinfo=UTC),
        True,
        "22:00:00",
        "06:00:00",
        ["monday"],
        "Asia/Kolkata",
    )
    # Tuesday 06:30 IST = 2026-12-01 01:00 UTC (outside window)
    assert not is_within_charging_schedule(
        datetime(2026, 12, 1, 1, 0, tzinfo=UTC),
        True,
        "22:00:00",
        "06:00:00",
        ["monday"],
        "Asia/Kolkata",
    )


def test_schedule_handles_dst_transition_with_zoneinfo():
    # 2026-03-08 is US Spring Forward in America/New_York (EST -5 -> EDT -4 at 02:00)
    # 06:30 UTC = 01:30 EST (inside 01:00-03:30)
    assert is_within_charging_schedule(
        datetime(2026, 3, 8, 6, 30, tzinfo=UTC),
        True,
        "01:00:00",
        "03:30:00",
        ["sunday"],
        "America/New_York",
    )
    # 07:15 UTC = 03:15 EDT (inside 01:00-03:30)
    assert is_within_charging_schedule(
        datetime(2026, 3, 8, 7, 15, tzinfo=UTC),
        True,
        "01:00:00",
        "03:30:00",
        ["sunday"],
        "America/New_York",
    )
    # 07:45 UTC = 03:45 EDT (outside 01:00-03:30)
    assert not is_within_charging_schedule(
        datetime(2026, 3, 8, 7, 45, tzinfo=UTC),
        True,
        "01:00:00",
        "03:30:00",
        ["sunday"],
        "America/New_York",
    )
