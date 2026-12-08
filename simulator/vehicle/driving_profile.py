import math

CYCLE_SECONDS = 120.0
MAX_SUBSTEP_SECONDS = 2.0
PHASE_BOUNDARIES = (8.0, 45.0, 73.0, 81.0, 85.0, 112.0, 120.0)


def target_speed_at(driving_elapsed_seconds: float, max_speed_kph: float) -> float:
    """Return the deterministic target speed (km/h) at a given driving time."""
    t = driving_elapsed_seconds % CYCLE_SECONDS
    if t < 8.0:
        return 0.82 * max_speed_kph * (t / 8.0)
    if t < 45.0:
        return 0.82 * max_speed_kph + 0.10 * max_speed_kph * math.sin(
            2.0 * math.pi * (t - 8.0) / 37.0
        )
    if t < 73.0:
        return 0.82 * max_speed_kph + 0.18 * max_speed_kph * math.sin(
            math.pi * (t - 45.0) / 28.0
        )
    if t < 81.0:
        return 0.82 * max_speed_kph * (1.0 - (t - 73.0) / 8.0)
    if t < 85.0:
        return 0.0
    if t < 112.0:
        u = (t - 85.0) / 27.0
        return 0.85 * max_speed_kph * (1.0 - (1.0 - u) ** 2)
    return 0.85 * max_speed_kph * (1.0 - (t - 112.0) / 8.0)


def advance_driving_step(
    current_speed_kph: float,
    driving_elapsed_seconds: float,
    elapsed_seconds: float,
    max_speed_kph: float,
) -> tuple[float, float, float]:
    """Integrate speed and trapezoidal distance across bounded substeps."""
    accel_rate = max(4.0, max_speed_kph * 0.15)
    decel_rate = max(5.0, max_speed_kph * 0.20)
    speed = max(0.0, min(max_speed_kph, current_speed_kph))
    elapsed = driving_elapsed_seconds
    remaining = elapsed_seconds
    distance_km = 0.0

    while remaining > 1e-12:
        cycle_t = elapsed % CYCLE_SECONDS
        next_boundary = next(
            (b for b in PHASE_BOUNDARIES if b > cycle_t + 1e-12),
            CYCLE_SECONDS,
        )
        dt = min(remaining, MAX_SUBSTEP_SECONDS, next_boundary - cycle_t)
        elapsed += dt
        remaining -= dt

        target = target_speed_at(elapsed, max_speed_kph)
        next_speed = max(
            speed - decel_rate * dt,
            min(speed + accel_rate * dt, target),
        )
        next_speed = max(0.0, min(max_speed_kph, next_speed))
        distance_km += ((speed + next_speed) / 2.0) * dt / 3600.0
        speed = next_speed

    return speed, distance_km, elapsed
