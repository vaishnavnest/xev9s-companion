from datetime import UTC, datetime, time, timedelta
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError


def validate_timezone(timezone: str) -> str:
    """Validate and normalize an IANA timezone identifier."""
    normalized = timezone.strip()
    if not normalized:
        raise ValueError("Timezone cannot be empty")
    try:
        ZoneInfo(normalized)
    except ZoneInfoNotFoundError as exc:
        raise ValueError(f"Unknown timezone: {normalized}") from exc
    return normalized


def _parse_time(value: str | None) -> time | None:
    if value is None:
        return None
    if isinstance(value, time):
        return value
    return time.fromisoformat(value)


def is_within_charging_schedule(
    current_time: datetime | None,
    schedule_enabled: bool,
    scheduled_start_time: str | None,
    scheduled_end_time: str | None,
    scheduled_days: list[str],
    timezone: str,
) -> bool:
    """Return whether charging is permitted at current_time under the schedule."""
    if not schedule_enabled:
        return True

    start = _parse_time(scheduled_start_time)
    end = _parse_time(scheduled_end_time)
    if start is None or end is None or not scheduled_days or start == end:
        return False

    now_utc = current_time if current_time is not None else datetime.now(UTC)
    if now_utc.tzinfo is None or now_utc.utcoffset() is None:
        raise ValueError("current_time must be timezone-aware")

    tz = ZoneInfo(validate_timezone(timezone))
    local_now = now_utc.astimezone(tz)
    local_time = local_now.time().replace(tzinfo=None)
    allowed_days = {day.strip().lower() for day in scheduled_days if day.strip()}

    if start < end:
        today_name = local_now.strftime("%A").lower()
        return today_name in allowed_days and start <= local_time < end

    # Schedule crosses midnight (e.g. 22:00 -> 06:00).
    if local_time >= start:
        return local_now.strftime("%A").lower() in allowed_days
    if local_time < end:
        yesterday_name = (local_now - timedelta(days=1)).strftime("%A").lower()
        return yesterday_name in allowed_days
    return False
