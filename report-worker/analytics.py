"""Analytics and formatting helpers for XEV 9S trip & energy reports."""

from collections import defaultdict
from datetime import UTC, date, datetime, time, timedelta
from typing import Any


def parse_date_range(
    from_str: str | None,
    to_str: str | None,
) -> tuple[date | None, date | None, datetime | None, datetime | None]:
    """Parse ISO YYYY-MM-DD bounds into UTC [start, end) datetime boundaries."""
    if from_str is None and to_str is None:
        return None, None, None, None
    if not from_str or not to_str:
        raise ValueError("Both 'from' and 'to' dates must be provided together")

    from_date = date.fromisoformat(from_str)
    to_date = date.fromisoformat(to_str)
    if from_date > to_date:
        raise ValueError("'from' date cannot be after 'to' date")

    start_dt = datetime.combine(from_date, time.min, tzinfo=UTC)
    end_dt = datetime.combine(to_date + timedelta(days=1), time.min, tzinfo=UTC)
    return from_date, to_date, start_dt, end_dt


def _sum_valid(values: list[float | int | None], precision: int = 2) -> float | None:
    valid = [float(v) for v in values if v is not None]
    return round(sum(valid), precision) if valid else None


def format_duration_minutes(duration_seconds: float | None) -> str:
    """Convert duration_seconds to a formatted minutes string."""
    if duration_seconds is None:
        return "N/A"
    return f"{float(duration_seconds) / 60.0:.1f}"


def format_location(location: dict[str, Any] | None) -> str:
    """Format a trip NamedLocation dict into a human-readable string."""
    if not isinstance(location, dict):
        return "N/A"
    desc = location.get("description")
    if desc:
        return str(desc)
    lat = location.get("latitude")
    lon = location.get("longitude")
    if lat is not None and lon is not None:
        return f"{float(lat):.4f}, {float(lon):.4f}"
    return "N/A"


def compute_trip_summary(trips: list[dict[str, Any]]) -> dict[str, Any]:
    """Compute driving & energy summary metrics from completed trip records."""
    if not trips:
        return {
            "trip_count": 0,
            "total_distance_km": None,
            "total_duration_seconds": None,
            "average_speed_kmh": None,
            "total_energy_kwh": None,
            "efficiency_kwh_per_100_km": None,
        }

    total_distance = _sum_valid([t.get("distance_km") for t in trips])
    durations = [
        int(t["duration_seconds"])
        for t in trips
        if t.get("duration_seconds") is not None
    ]
    total_duration = sum(durations) if durations else None
    total_energy = _sum_valid([t.get("energy_consumed_kwh") for t in trips])

    avg_speed = None
    if total_distance is not None and total_duration is not None and total_duration > 0:
        avg_speed = round((total_distance / total_duration) * 3600, 1)

    efficiency = None
    if total_energy is not None and total_distance is not None and total_distance > 0:
        efficiency = round((total_energy / total_distance) * 100, 2)

    return {
        "trip_count": len(trips),
        "total_distance_km": total_distance,
        "total_duration_seconds": total_duration,
        "average_speed_kmh": avg_speed,
        "total_energy_kwh": total_energy,
        "efficiency_kwh_per_100_km": efficiency,
    }


def compute_energy_trend(trips: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Group completed trips into daily UTC energy & distance buckets."""
    buckets: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for trip in trips:
        started = trip.get("started_at")
        key = str(started)[:10] if started is not None else "unknown"
        buckets[key].append(trip)

    return [
        {
            "date": day_key,
            "trip_count": len(buckets[day_key]),
            "distance_km": _sum_valid([t.get("distance_km") for t in buckets[day_key]]),
            "energy_kwh": _sum_valid(
                [t.get("energy_consumed_kwh") for t in buckets[day_key]]
            ),
        }
        for day_key in sorted(buckets.keys())
    ]


def compute_charging_summary(sessions: list[dict[str, Any]]) -> dict[str, Any]:
    """Summarize recorded charging session metrics without fabricating kWh totals."""
    if not sessions:
        return {
            "session_count": 0,
            "total_duration_seconds": None,
            "average_power_kw": None,
            "peak_power_kw": None,
        }

    durations = [
        float(s["duration_seconds"])
        for s in sessions
        if s.get("duration_seconds") is not None
    ]
    avg_powers = [
        float(s.get("average_charging_power_kw") or s["charging_power_kw"])
        for s in sessions
        if (s.get("average_charging_power_kw") or s.get("charging_power_kw")) is not None
    ]
    peak_powers = [
        float(s.get("peak_charging_power_kw") or s["charging_power_kw"])
        for s in sessions
        if (s.get("peak_charging_power_kw") or s.get("charging_power_kw")) is not None
    ]

    return {
        "session_count": len(sessions),
        "total_duration_seconds": round(sum(durations), 1) if durations else None,
        "average_power_kw": (
            round(sum(avg_powers) / len(avg_powers), 2) if avg_powers else None
        ),
        "peak_power_kw": round(max(peak_powers), 2) if peak_powers else None,
    }
