from datetime import UTC, datetime

import pytest

from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import (
    ChargingStatus,
    OperatingState,
    VehicleState,
)


def test_charging_updates_battery_and_range() -> None:
    state = VehicleState(
        vehicle_id="XEV-002",
        battery_percentage=50.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
    )
    engine = SimulationEngine(state)

    # 2026-11-30 17:00 UTC is Monday 22:30 IST (within Monday 22:00-06:00).
    engine.advance(3600, current_time=datetime(2026, 11, 30, 17, 0, tzinfo=UTC))

    assert state.battery_percentage == pytest.approx(62.0)
    assert state.estimated_range_km == pytest.approx(232.5)
    assert state.charging_power_kw == 7.2


def test_scheduled_pause_preserves_state_until_charging_resumes() -> None:
    state = VehicleState(
        vehicle_id="XEV-016",
        battery_percentage=50.0,
        estimated_range_km=187.5,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
        charging_power_kw=7.2,
    )
    engine = SimulationEngine(state)
    engine.update_charging_preferences(
        {
            "schedule_enabled": True,
            "scheduled_start_time": "22:00:00",
            "scheduled_end_time": "06:00:00",
            "scheduled_days": ["monday"],
            "timezone": "UTC",
        }
    )

    engine.advance(
        600,
        current_time=datetime(2026, 11, 30, 20, 0, tzinfo=UTC),
    )
    paused_version = state.state_version
    paused_timestamp = state.updated_at
    paused_battery = state.battery_percentage
    paused_range = state.estimated_range_km

    assert state.operating_state == OperatingState.CHARGING
    assert state.charging_status == ChargingStatus.PAUSED
    assert state.charging_power_kw == 0.0
    assert paused_battery == 50.0

    engine.advance(
        600,
        current_time=datetime(2026, 11, 30, 20, 10, tzinfo=UTC),
    )

    assert state.state_version == paused_version
    assert state.updated_at == paused_timestamp
    assert state.battery_percentage == paused_battery
    assert state.estimated_range_km == paused_range
    assert state.charging_status == ChargingStatus.PAUSED
    assert state.charging_power_kw == 0.0

    engine.advance(
        600,
        current_time=datetime(2026, 11, 30, 22, 30, tzinfo=UTC),
    )

    assert state.operating_state == OperatingState.CHARGING
    assert state.charging_status == ChargingStatus.CHARGING
    assert state.charging_power_kw == 7.2
    assert state.battery_percentage > paused_battery
    assert state.estimated_range_km > paused_range
    assert state.state_version == paused_version + 1


def test_charging_completion_stops_vehicle_charging() -> None:
    state = VehicleState(
        vehicle_id="XEV-003",
        battery_percentage=99.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
    )
    engine = SimulationEngine(state)

    # 2026-11-30 17:00 UTC is Monday 22:30 IST (within Monday 22:00-06:00).
    engine.advance(3600, current_time=datetime(2026, 11, 30, 17, 0, tzinfo=UTC))

    assert state.battery_percentage == 100.0
    assert state.operating_state == OperatingState.PARKED
    assert state.charging_status == ChargingStatus.DISCONNECTED
    assert state.charging_power_kw == 0.0
    assert state.estimated_range_km == pytest.approx(375.0)


def test_already_full_battery_completes_charging() -> None:
    state = VehicleState(
        vehicle_id="XEV-004",
        battery_percentage=100.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
    )
    engine = SimulationEngine(state)

    engine.advance(60)

    assert state.operating_state == OperatingState.PARKED
    assert state.charging_power_kw == 0.0


def test_charging_stops_at_configured_target_percentage() -> None:
    state = VehicleState(
        vehicle_id="XEV-012",
        battery_percentage=78.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
    )
    engine = SimulationEngine(state)
    engine.update_charging_preferences(
        {
            "target_percentage": 80.0,
            "stop_charging_at_target": True,
            "schedule_enabled": True,
            "scheduled_start_time": "22:00:00",
            "scheduled_end_time": "06:00:00",
            "scheduled_days": ["monday"],
            "timezone": "Asia/Kolkata",
        }
    )

    # 2026-11-30 17:00 UTC is Monday 22:30 IST (within Monday 22:00-06:00).
    engine.advance(3600, current_time=datetime(2026, 11, 30, 17, 0, tzinfo=UTC))

    assert state.battery_percentage == 80.0
    assert state.operating_state == OperatingState.PARKED
    assert state.charging_status == ChargingStatus.DISCONNECTED
    assert state.charging_power_kw == 0.0
    assert engine.schedule_enabled is True
    assert engine.scheduled_days == ["monday"]


def test_charging_ignores_target_when_stop_at_target_disabled() -> None:
    state = VehicleState(
        vehicle_id="XEV-013",
        battery_percentage=78.0,
        operating_state=OperatingState.CHARGING,
        charging_status=ChargingStatus.CHARGING,
    )
    engine = SimulationEngine(state)
    engine.update_charging_preferences(
        {
            "target_percentage": 80.0,
            "stop_charging_at_target": False,
        }
    )

    # 2026-11-30 17:00 UTC is Monday 22:30 IST (within Monday 22:00-06:00).
    engine.advance(3600, current_time=datetime(2026, 11, 30, 17, 0, tzinfo=UTC))

    assert state.battery_percentage == pytest.approx(90.0)
    assert state.operating_state == OperatingState.CHARGING
