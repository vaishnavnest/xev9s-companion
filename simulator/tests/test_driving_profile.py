import pytest

from simulator.vehicle.driving_profile import advance_driving_step
from simulator.vehicle.simulation_engine import SimulationEngine
from simulator.vehicle.state import OperatingState, VehicleState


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
