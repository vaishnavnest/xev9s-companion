from datetime import UTC, datetime

import pytest

from simulator.vehicle.charging_schedule import is_within_charging_schedule
from simulator.vehicle.charging_tracker import ChargingEventTracker
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import ChargingStatus, OperatingState, VehicleState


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


def test_charging_waits_outside_schedule_and_resumes_inside():
    state = VehicleState(
        vehicle_id="XEV-020",
        battery_percentage=50.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
        charging_power_kw=7.2,
    )
    engine = SimulationEngine(state)
    engine.update_charging_preferences(
        {
            "target_percentage": 80.0,
            "schedule_enabled": True,
            "scheduled_start_time": "22:00:00",
            "scheduled_end_time": "06:00:00",
            "scheduled_days": ["monday"],
            "timezone": "UTC",
        }
    )
    tracker = ChargingEventTracker()

    # Outside schedule: Monday 20:00 UTC -> no energy added, no fabricated charging_started
    outside_t1 = datetime(2026, 11, 30, 20, 0, tzinfo=UTC)
    engine.advance(600, current_time=outside_t1)
    assert state.battery_percentage == 50.0
    assert state.operating_state == OperatingState.CHARGING
    assert state.charging_status == ChargingStatus.PAUSED
    assert state.charging_power_kw == 0.0
    assert tracker.evaluate(state, engine, current_time=outside_t1) == []

    # Inside schedule: Monday 22:30 UTC -> starts and charges
    inside_t = datetime(2026, 11, 30, 22, 30, tzinfo=UTC)
    engine.advance(600, current_time=inside_t)
    assert state.battery_percentage > 50.0
    assert state.charging_status == ChargingStatus.CHARGING
    assert state.charging_power_kw == 7.2
    events = tracker.evaluate(state, engine, current_time=inside_t)
    assert [e["event_type"] for e in events] == ["charging_started"]

    # Outside schedule again: Tuesday 06:05 UTC -> pauses without adding energy
    saved_soc = state.battery_percentage
    outside_t2 = datetime(2026, 12, 1, 6, 5, tzinfo=UTC)
    engine.advance(600, current_time=outside_t2)
    assert state.battery_percentage == saved_soc
    assert state.charging_status == ChargingStatus.PAUSED
    assert state.charging_power_kw == 0.0
    pause_events = tracker.evaluate(state, engine, current_time=outside_t2)
    assert [e["event_type"] for e in pause_events] == ["paused"]

    # Back inside schedule: next Monday 22:30 UTC -> resumes
    inside_next = datetime(2026, 12, 7, 22, 30, tzinfo=UTC)
    engine.advance(600, current_time=inside_next)
    assert state.battery_percentage > saved_soc
    resume_events = tracker.evaluate(state, engine, current_time=inside_next)
    assert [e["event_type"] for e in resume_events] == ["resumed"]


def test_invalid_timezone_raises_value_error():
    state = VehicleState(vehicle_id="XEV-021")
    engine = SimulationEngine(state)
    with pytest.raises(ValueError, match="Unknown timezone"):
        engine.update_charging_preferences({"timezone": "Invalid/Zone"})


def test_scheduled_charging_scenario_updates_version_once_while_waiting_and_resumes(monkeypatch):
    from simulator.mqtt_cli import create_scenario_executor
    from simulator.scenarios.models import ScenarioType
    from simulator.vehicle.state_coordinator import compute_state_hash

    state = VehicleState(vehicle_id="XEV-022", battery_percentage=50.0)
    engine = SimulationEngine(state)
    engine.update_charging_preferences(
        {"target_percentage": 80.0, "stop_charging_at_target": True}
    )
    executor = create_scenario_executor(state, ScenarioType.CHARGING_TO_TARGET, engine=engine)
    executor.start()
    v_start = state.state_version
    initial_battery = state.battery_percentage
    initial_range = state.estimated_range_km
    assert state.charging_power_kw == 7.2

    monkeypatch.setattr(engine, "is_charging_allowed", lambda _t=None: False)
    u1 = executor.advance(5.0)
    paused_timestamp = state.updated_at
    assert state.operating_state == OperatingState.CHARGING
    assert state.charging_status == ChargingStatus.PAUSED
    assert state.charging_power_kw == 0.0
    assert state.battery_percentage == initial_battery
    assert state.estimated_range_km == initial_range
    assert state.state_version == v_start + 1
    assert u1.telemetry["state_hash"] == compute_state_hash(state)
    assert u1.telemetry["charging_status"] == ChargingStatus.PAUSED.value

    u2 = executor.advance(5.0)
    u3 = executor.advance(5.0)
    assert state.state_version == v_start + 1
    assert state.updated_at == paused_timestamp
    assert u2.telemetry["state_hash"] == u1.telemetry["state_hash"]
    assert u3.telemetry["state_hash"] == u1.telemetry["state_hash"]
    assert u2.telemetry["charging_status"] == ChargingStatus.PAUSED.value
    assert u3.telemetry["charging_status"] == ChargingStatus.PAUSED.value

    monkeypatch.setattr(engine, "is_charging_allowed", lambda _t=None: True)
    u4 = executor.advance(60.0)
    assert state.charging_status == ChargingStatus.CHARGING
    assert state.charging_power_kw == 7.2
    assert state.battery_percentage > 50.0
    assert state.state_version == v_start + 2
    assert u4.telemetry["state_hash"] == compute_state_hash(state)
