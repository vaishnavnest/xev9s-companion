import pytest

from simulator.scenarios.models import ScenarioConfig, ScenarioStatus, ScenarioType
from simulator.scenarios.route import calculate_distance
from simulator.tests.scenario_executor_test_helpers import create_executor


def test_driving_route_completes_journey() -> None:
    executor = create_executor(
        ScenarioType.DRIVING_ROUTE,
        ScenarioConfig(route=((0, 0), (0, 0.01))),
    )

    executor.start()
    update = executor.advance(120)

    assert update.status == ScenarioStatus.COMPLETED
    assert update.telemetry["operating_state"] == "parked"
    assert any(
        event.event_type == "JOURNEY_COMPLETED"
        for event in update.events
    )


def test_completed_journey_uses_route() -> None:
    executor = create_executor(
        ScenarioType.COMPLETED_JOURNEY,
        ScenarioConfig(route=((0, 0), (0, 0.01))),
    )

    executor.start()
    update = executor.advance(120)

    assert update.status == ScenarioStatus.COMPLETED
    assert update.telemetry["operating_state"] == "parked"


def test_driving_scenario_requires_route() -> None:
    executor = create_executor(ScenarioType.DRIVING_ROUTE)

    with pytest.raises(ValueError, match="route is required"):
        executor.start()


def test_short_route_completes_without_odometer_overshoot() -> None:
    route = ((12.9716, 77.5946), (12.9716, 77.5947))
    route_dist = calculate_distance(route[0], route[1])
    executor = create_executor(
        ScenarioType.DRIVING_ROUTE,
        ScenarioConfig(route=route),
    )

    executor.start()
    update = executor.advance(60.0)

    assert update.status == ScenarioStatus.COMPLETED
    assert executor.state.odometer_km <= route_dist + 1e-9
    assert executor.state.latitude == pytest.approx(route[-1][0])
    assert executor.state.longitude == pytest.approx(route[-1][1])
    completed = [e for e in update.events if e.event_type == "JOURNEY_COMPLETED"]
    assert len(completed) == 1
    with pytest.raises(ValueError, match="running scenario"):
        executor.advance(1.0)


def test_partial_step_completion_reaches_final_waypoint_accurately() -> None:
    route = ((0.0, 0.0), (0.0, 0.003))
    route_dist = calculate_distance(route[0], route[1])
    executor = create_executor(
        ScenarioType.COMPLETED_JOURNEY,
        ScenarioConfig(route=route),
    )

    executor.start()
    update = executor.advance(120.0)

    assert update.status == ScenarioStatus.COMPLETED
    assert executor.state.odometer_km <= route_dist + 1e-9
    assert executor.state.latitude == pytest.approx(route[-1][0])
    assert executor.state.longitude == pytest.approx(route[-1][1])
    assert sum(1 for e in update.events if e.event_type == "JOURNEY_COMPLETED") == 1


def test_temporary_stop_does_not_complete_journey() -> None:
    route = ((0.0, 0.0), (0.0, 0.05))
    executor = create_executor(
        ScenarioType.DRIVING_ROUTE,
        ScenarioConfig(route=route),
    )

    executor.start()
    executor.advance(81.0)
    odometer_at_stop = executor.state.odometer_km
    update = executor.advance(4.0)  # Phase 5: temporary stop (81s..85s)

    assert update.status == ScenarioStatus.RUNNING
    assert executor.state.speed_kph == 0.0
    assert executor.state.odometer_km == pytest.approx(odometer_at_stop)
    assert not any(e.event_type == "JOURNEY_COMPLETED" for e in update.events)


def test_tiny_remaining_distance_while_accelerating_does_not_overshoot() -> None:
    route = ((0.0, 0.0), (0.0, 0.0005))  # ~55.6 meters
    route_dist = calculate_distance(route[0], route[1])
    executor = create_executor(
        ScenarioType.DRIVING_ROUTE,
        ScenarioConfig(route=route),
    )

    executor.start()
    # Advance near the end while still accelerating from 0 km/h
    first_update = executor.advance(6.5)
    assert first_update.status == ScenarioStatus.RUNNING
    assert 0.0 < executor.state.speed_kph < 60.0
    assert executor.state.odometer_km < route_dist

    # Complete the tiny remaining distance while accelerating
    final_update = executor.advance(10.0)
    assert final_update.status == ScenarioStatus.COMPLETED
    assert executor.state.odometer_km <= route_dist + 1e-9
    assert executor.state.latitude == pytest.approx(route[-1][0])
    assert executor.state.longitude == pytest.approx(route[-1][1])
    assert sum(1 for e in final_update.events if e.event_type == "JOURNEY_COMPLETED") == 1


def test_safe_step_never_exceeds_either_upper_bound() -> None:
    route = ((0.0, 0.0), (0.0, 0.00005))  # ~5.56 meters
    route_dist = calculate_distance(route[0], route[1])
    executor = create_executor(
        ScenarioType.DRIVING_ROUTE,
        ScenarioConfig(route=route),
    )
    recorded_steps: list[float] = []
    original_advance = executor.engine.advance

    def spy_advance(seconds: float) -> object:
        recorded_steps.append(seconds)
        return original_advance(seconds)

    executor.engine.advance = spy_advance  # type: ignore[method-assign]
    executor.start()
    update = executor.advance(5.0)

    max_allowed_at_top_speed = route_dist / executor.engine.config.driving_speed_kph * 3600.0
    assert recorded_steps
    assert recorded_steps[0] <= max_allowed_at_top_speed + 1e-12
    assert update.status == ScenarioStatus.COMPLETED
    assert executor.state.odometer_km <= route_dist + 1e-9
