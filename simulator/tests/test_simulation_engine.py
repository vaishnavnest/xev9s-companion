
from datetime import UTC, datetime

import pytest

from simulator.vehicle.driving_profile import (
    CYCLE_SECONDS,
    advance_driving_step,
)
from simulator.vehicle.simulation_engine import (
    SimulationConfig,
    SimulationEngine,
)
from simulator.vehicle.state import (
    OperatingState,
    VehicleState,
)


def test_driving_updates_vehicle_measurements() -> None:
    state = VehicleState(
        vehicle_id="XEV-001",
        operating_state=OperatingState.DRIVING,
    )
    engine = SimulationEngine(state)

    engine.advance(3600)

    expected_energy = state.odometer_km * engine.config.energy_consumption_kwh_per_100km / 100
    expected_battery = 80.0 - (expected_energy / engine.config.battery_capacity_kwh * 100)
    expected_range = (
        expected_battery
        * engine.config.battery_capacity_kwh
        / engine.config.energy_consumption_kwh_per_100km
    )
    assert 0.0 <= state.speed_kph <= engine.config.driving_speed_kph
    assert 0.0 < state.odometer_km < 60.0
    assert state.battery_percentage == pytest.approx(expected_battery)
    assert state.estimated_range_km == pytest.approx(expected_range)


def test_parked_vehicle_measurements_remain_unchanged() -> None:
    state = VehicleState(vehicle_id="XEV-005")
    engine = SimulationEngine(state)

    engine.advance(60)

    assert state.battery_percentage == 80.0
    assert state.odometer_km == 0.0
    assert state.speed_kph == 0.0


def test_custom_simulation_configuration() -> None:
    state = VehicleState(
        vehicle_id="XEV-006",
        operating_state=OperatingState.DRIVING,
    )
    config = SimulationConfig(
        driving_speed_kph=100.0,
        energy_consumption_kwh_per_100km=20.0,
        battery_capacity_kwh=80.0,
        charging_power_kw=11.0,
    )

    SimulationEngine(state, config).advance(3600)

    expected_energy = state.odometer_km * config.energy_consumption_kwh_per_100km / 100
    expected_battery = 80.0 - (expected_energy / config.battery_capacity_kwh * 100)
    assert 0.0 <= state.speed_kph <= config.driving_speed_kph
    assert 0.0 < state.odometer_km < 100.0
    assert state.battery_percentage == pytest.approx(expected_battery)


def test_battery_depletion_stops_driving_safely() -> None:
    state = VehicleState(
        vehicle_id="XEV-007",
        battery_percentage=1.0,
        operating_state=OperatingState.DRIVING,
    )
    engine = SimulationEngine(state)

    engine.advance(3600)

    assert state.battery_percentage == 0.0
    assert state.operating_state == OperatingState.PARKED
    assert state.speed_kph == 0.0
    assert state.odometer_km == pytest.approx(3.75)
    assert state.estimated_range_km == 0.0


def test_insufficient_battery_does_not_overshoot() -> None:
    state = VehicleState(
        vehicle_id="XEV-008",
        battery_percentage=1.0,
        operating_state=OperatingState.DRIVING,
    )
    engine = SimulationEngine(state)

    engine.advance(3600)

    assert state.battery_percentage >= 0.0
    assert state.odometer_km <= 3.75


def test_simulation_updates_timestamp() -> None:
    previous = datetime(2026, 1, 1, tzinfo=UTC)
    state = VehicleState(
        vehicle_id="XEV-009",
        operating_state=OperatingState.DRIVING,
        updated_at=previous,
    )

    SimulationEngine(state).advance(60)

    assert state.updated_at > previous
    assert state.updated_at.tzinfo is not None


def test_failed_validation_does_not_change_state() -> None:
    state = VehicleState(
        vehicle_id="XEV-010",
        operating_state=OperatingState.DRIVING,
    )
    previous_timestamp = state.updated_at
    engine = SimulationEngine(state)

    with pytest.raises(ValueError, match="elapsed_seconds"):
        engine.advance(0)

    assert state.battery_percentage == 80.0
    assert state.odometer_km == 0.0
    assert state.updated_at == previous_timestamp


@pytest.mark.parametrize(
    "elapsed",
    [0, -1, float("nan"), float("inf")],
)
def test_rejects_invalid_elapsed_time(elapsed: float) -> None:
    engine = SimulationEngine(VehicleState(vehicle_id="XEV-011"))

    with pytest.raises(ValueError, match="elapsed_seconds"):
        engine.advance(elapsed)


@pytest.mark.parametrize(
    "config",
    [
        {"driving_speed_kph": 0},
        {"energy_consumption_kwh_per_100km": -1},
        {"battery_capacity_kwh": float("inf")},
        {"charging_power_kw": float("nan")},
    ],
)
def test_rejects_invalid_simulation_configuration(
    config: dict[str, float],
) -> None:
    with pytest.raises(ValueError, match="finite and positive"):
        SimulationConfig(**config)


def test_driving_profile_seven_phases_and_cycle_continuity() -> None:
    state = VehicleState(vehicle_id="XEV-012", operating_state=OperatingState.DRIVING)
    engine = SimulationEngine(state)
    speeds: list[float] = [state.speed_kph]
    for _ in range(120):
        engine.advance(1.0)
        speeds.append(state.speed_kph)

    assert speeds[0] == 0.0
    assert 0.0 < speeds[4] < speeds[8]  # Phase 1: gradual acceleration
    assert len({round(s, 3) for s in speeds[9:45]}) > 5  # Phase 2: cruising variation
    assert max(speeds[45:74]) == pytest.approx(60.0, abs=0.5)  # Phase 3: higher-speed
    assert speeds[74] > speeds[78] > speeds[81]  # Phase 4: deceleration
    assert all(s == 0.0 for s in speeds[82:86])  # Phase 5: temporary stop at 0
    assert 0.0 < speeds[90] < speeds[112]  # Phase 6: resume & accelerate
    assert speeds[113] > speeds[117] > speeds[120]  # Phase 7: final deceleration
    assert speeds[120] == pytest.approx(0.0, abs=1e-9)  # Continuous at 120s boundary
    assert all(0.0 <= s <= 60.0 for s in speeds)


def test_driving_rate_limits_and_phase_boundary_integration() -> None:
    max_speed = 60.0
    accel_limit = max(4.0, max_speed * 0.15)
    decel_limit = max(5.0, max_speed * 0.20)
    speed = 0.0
    elapsed = 0.0
    for _ in range(240):
        next_speed, _, elapsed = advance_driving_step(speed, elapsed, 1.0, max_speed)
        assert next_speed - speed <= accel_limit + 1e-9
        assert speed - next_speed <= decel_limit + 1e-9
        assert 0.0 <= next_speed <= max_speed
        speed = next_speed

    # Advancing across a phase boundary in one call matches stopping at the boundary.
    s_direct, d_direct, e_direct = advance_driving_step(0.0, 7.0, 2.0, max_speed)
    s1, d1, e1 = advance_driving_step(0.0, 7.0, 1.0, max_speed)
    s2, d2, e2 = advance_driving_step(s1, e1, 1.0, max_speed)
    assert s_direct == pytest.approx(s2)
    assert d_direct == pytest.approx(d1 + d2)
    assert e_direct == pytest.approx(e2)


def test_trapezoidal_distance_and_long_interval_consistency() -> None:
    state_stepped = VehicleState(vehicle_id="XEV-013", operating_state=OperatingState.DRIVING)
    engine_stepped = SimulationEngine(state_stepped)
    for _ in range(int(CYCLE_SECONDS // 2)):
        engine_stepped.advance(2.0)

    state_long = VehicleState(vehicle_id="XEV-014", operating_state=OperatingState.DRIVING)
    engine_long = SimulationEngine(state_long)
    engine_long.advance(CYCLE_SECONDS)

    assert state_long.speed_kph == pytest.approx(state_stepped.speed_kph)
    assert state_long.odometer_km == pytest.approx(state_stepped.odometer_km)
    assert state_long.battery_percentage == pytest.approx(state_stepped.battery_percentage)
    assert state_long.estimated_range_km == pytest.approx(state_stepped.estimated_range_km)


def test_driving_elapsed_resets_when_leaving_driving_state() -> None:
    state = VehicleState(vehicle_id="XEV-015", operating_state=OperatingState.DRIVING)
    engine = SimulationEngine(state)
    engine.advance(59.0)
    assert state.speed_kph > 40.0

    state.operating_state = OperatingState.PARKED
    state.speed_kph = 0.0
    engine.advance(1.0)
    assert engine._driving_elapsed_seconds == 0.0

    state.operating_state = OperatingState.DRIVING
    engine.advance(1.0)
    assert state.speed_kph < 10.0  # Starts from 0 km/h again, not mid-cycle
