"""Analytics and formatting helpers for XEV 9S trip & energy reports."""

import math
from collections import defaultdict
from datetime import UTC, date, datetime, time, timedelta
from typing import Any


def _parse_single_date(raw_val: Any) -> date:
    """Parse an ISO YYYY-MM-DD string or date object."""
    if isinstance(raw_val, date) and not isinstance(raw_val, datetime):
        return raw_val
    return date.fromisoformat(str(raw_val).strip())


def parse_date_range(
    from_str: Any,
    to_str: Any,
) -> tuple[date | None, date | None, datetime | None, datetime | None]:
    """Parse ISO YYYY-MM-DD bounds into UTC [start, end) datetime boundaries."""
    if from_str is None and to_str is None:
        return None, None, None, None
    if not from_str or not to_str:
        raise ValueError("Both 'from' and 'to' dates must be provided together")
    if not isinstance(from_str, str | date) or not isinstance(to_str, str | date):
        raise TypeError("Date bounds must be ISO YYYY-MM-DD strings")

    from_date = _parse_single_date(from_str)
    to_date = _parse_single_date(to_str)
    if from_date > to_date:
        raise ValueError("'from' date cannot be after 'to' date")

    start_dt = datetime.combine(from_date, time.min, tzinfo=UTC)
    end_dt = datetime.combine(to_date + timedelta(days=1), time.min, tzinfo=UTC)
    return from_date, to_date, start_dt, end_dt


def _to_finite_float(value: Any) -> float | None:
    """Convert non-bool numbers/strings to a finite float, or return None."""
    if value is None or isinstance(value, bool):
        return None
    try:
        parsed = float(value)
    except (TypeError, ValueError):
        return None
    return parsed if math.isfinite(parsed) else None


def _sum_valid(values: list[Any], precision: int = 2) -> float | None:
    """Sum finite numeric values rounded to precision, or return None if empty."""
    valid = [num for v in values if (num := _to_finite_float(v)) is not None]
    return round(sum(valid), precision) if valid else None


def _first_finite(doc: dict[str, Any], *keys: str) -> float | None:
    """Return the first finite numeric field present (preserving 0.0)."""
    for key in keys:
        val = _to_finite_float(doc.get(key))
        if val is not None:
            return val
    return None


def _utc_day_key(raw_ts: Any) -> str:
    """Extract YYYY-MM-DD in UTC from a datetime or ISO-8601 string."""
    if raw_ts is None:
        return "unknown"
    if isinstance(raw_ts, datetime):
        dt = raw_ts if raw_ts.tzinfo else raw_ts.replace(tzinfo=UTC)
        return dt.astimezone(UTC).date().isoformat()
    if isinstance(raw_ts, date):
        return raw_ts.isoformat()
    text = str(raw_ts).strip()
    if not text:
        return "unknown"
    try:
        parsed = datetime.fromisoformat(text)
    except ValueError:
        return text[:10] if len(text) >= 10 else "unknown"
    dt = parsed if parsed.tzinfo else parsed.replace(tzinfo=UTC)
    return dt.astimezone(UTC).date().isoformat()


def format_duration_minutes(duration_seconds: Any) -> str:
    """Convert duration_seconds to a formatted minutes string."""
    parsed = _to_finite_float(duration_seconds)
    if parsed is None or parsed < 0:
        return "N/A"
    return f"{parsed / 60.0:.1f}"


def format_location(location: dict[str, Any] | None) -> str:
    """Format a trip NamedLocation dict into a human-readable string."""
    if not isinstance(location, dict):
        return "N/A"
    desc = location.get("description")
    if desc:
        return str(desc)
    lat = _to_finite_float(location.get("latitude"))
    lon = _to_finite_float(location.get("longitude"))
    if lat is not None and lon is not None:
        return f"{lat:.4f}, {lon:.4f}"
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
        d for t in trips if (d := _to_finite_float(t.get("duration_seconds"))) is not None and d >= 0
    ]
    total_duration = round(sum(durations), 1) if durations else None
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
        buckets[_utc_day_key(trip.get("started_at"))].append(trip)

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
        d for s in sessions
        if (d := _to_finite_float(s.get("duration_seconds"))) is not None and d >= 0
    ]
    avg_powers = [
        p for s in sessions
        if (p := _first_finite(s, "average_charging_power_kw", "charging_power_kw")) is not None
    ]
    peak_powers = [
        p for s in sessions
        if (p := _first_finite(s, "peak_charging_power_kw", "charging_power_kw")) is not None
    ]

    return {
        "session_count": len(sessions),
        "total_duration_seconds": round(sum(durations), 1) if durations else None,
        "average_power_kw": (
            round(sum(avg_powers) / len(avg_powers), 2) if avg_powers else None
        ),
        "peak_power_kw": round(max(peak_powers), 2) if peak_powers else None,
    }
