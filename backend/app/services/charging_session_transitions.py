from datetime import UTC, datetime
from math import isfinite

from backend.app.core.exceptions import (
    InvalidChargingTransitionError,
)
from backend.app.repositories.charging_session_repository import (
    ChargingSessionRepository,
)
from backend.app.schemas.charging_event import ChargingEvent
from backend.app.schemas.charging_session import ChargingSessionStatus
from backend.app.services.trip_calculations import normalize_utc_datetime


class ChargingSessionTransitions:
    """Validates and applies charging session state transitions."""

    def __init__(self, session_repository: ChargingSessionRepository):
        self.session_repository = session_repository

    @staticmethod
    def require_status(
        active_session: dict,
        expected: ChargingSessionStatus,
    ) -> None:
        """Ensure the session is in the expected state."""

        if active_session["status"] != expected.value:
            raise InvalidChargingTransitionError(
                f"Expected session status: {expected.value}"
            )

    def pause(self, event: ChargingEvent, active_session: dict, session):
        self.require_status(active_session, ChargingSessionStatus.ACTIVE)

        self.session_repository.update_session(
            event.session_id,
            {
                "status": ChargingSessionStatus.PAUSED.value,
                "charging_power_kw": 0.0,
            },
            session=session,
        )

        return {"session_id": event.session_id, "status": "paused"}

    def resume(self, event: ChargingEvent, active_session: dict, session):
        self.require_status(active_session, ChargingSessionStatus.PAUSED)

        self.session_repository.update_session(
            event.session_id,
            {"status": ChargingSessionStatus.ACTIVE.value},
            session=session,
        )

        return {"session_id": event.session_id, "status": "active"}

    def update_progress(
        self,
        event: ChargingEvent,
        active_session: dict,
        session,
    ) -> dict:
        """Update battery and charging power measurements."""

        if (
            event.battery_percentage is None
            or event.charging_power_kw is None
            or not isfinite(event.charging_power_kw)
            or event.charging_power_kw < 0
        ):
            raise InvalidChargingTransitionError(
                "Charging progress requires valid battery and power values"
            )

        self.require_status(active_session, ChargingSessionStatus.ACTIVE)

        started_at = normalize_utc_datetime(active_session["started_at"])
        event_timestamp = normalize_utc_datetime(event.timestamp)

        if event_timestamp < started_at:
            raise InvalidChargingTransitionError(
                "Event timestamp cannot precede session start"
            )

        previous_average = active_session.get("average_charging_power_kw")
        if previous_average is None:
            sample_count = 0
            previous_average = 0.0
        else:
            sample_count = active_session.get("power_sample_count", 1)

        average = (previous_average * sample_count + event.charging_power_kw) / (
            sample_count + 1
        )
        previous_peak = active_session.get("peak_charging_power_kw")
        peak_power = max(
            previous_peak if previous_peak is not None else 0.0,
            event.charging_power_kw,
        )
        duration_seconds = (event_timestamp - started_at).total_seconds()

        self.session_repository.update_session(
            event.session_id,
            {
                "ending_battery_percentage": event.battery_percentage,
                "charging_power_kw": event.charging_power_kw,
                "average_charging_power_kw": average,
                "peak_charging_power_kw": peak_power,
                "power_sample_count": sample_count + 1,
                "duration_seconds": duration_seconds,
            },
            session=session,
        )

        return {
            "session_id": event.session_id,
            "status": "active",
            "duration_seconds": duration_seconds,
        }

    def close(
        self,
        event: ChargingEvent,
        active_session: dict,
        status: ChargingSessionStatus,
        session,
    ) -> dict:
        """Close a session with its final charging details."""

        started_at = normalize_utc_datetime(active_session["started_at"])
        event_timestamp = normalize_utc_datetime(event.timestamp)

        if event_timestamp < started_at:
            raise InvalidChargingTransitionError(
                "Event timestamp cannot precede session start"
            )

        self.session_repository.update_session(
            event.session_id,
            {
                "status": status.value,
                "ended_at": event_timestamp,
                "ending_battery_percentage": event.battery_percentage,
                "charging_power_kw": 0.0,
                "duration_seconds": (event_timestamp - started_at).total_seconds(),
                "interruption_reason": event.interruption_reason,
                "updated_at": datetime.now(UTC),
            },
            session=session,
        )

        return {"session_id": event.session_id, "status": status.value}
