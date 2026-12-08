from backend.app.core.exceptions import (
    ChargingSessionAlreadyActiveError,
    InvalidChargingTransitionError,
)
from backend.app.models.charging_session import (
    create_charging_session_document,
)
from backend.app.repositories.charging_session_repository import (
    ChargingSessionRepository,
)
from backend.app.schemas.charging_event import (
    ChargingEvent,
    ChargingEventType,
)
from backend.app.schemas.charging_session import ChargingSessionStatus
from backend.app.services.charging_session_transitions import (
    ChargingSessionTransitions,
)


class ChargingSessionLifecycle:
    """Manages charging session creation and state changes."""

    def __init__(self, session_repository: ChargingSessionRepository):
        self.session_repository = session_repository
        self.transitions = ChargingSessionTransitions(session_repository)

    def start(self, event: ChargingEvent, session) -> dict:
        """Create a new charging session."""

        if not event.session_id or event.battery_percentage is None:
            raise InvalidChargingTransitionError(
                "Starting requires a session ID and battery percentage"
            )

        existing = self.session_repository.get_active_session(
            event.vehicle_id,
            session=session,
        )

        if existing is not None:
            raise ChargingSessionAlreadyActiveError(
                "Vehicle already has an active charging session"
            )

        document = create_charging_session_document(
            event,
            event.target_percentage or 100.0,
        )

        try:
            self.session_repository.create_session(
                event,
                document["target_percentage"],
                session=session,
            )
        except ValueError as exc:
            if (
                self.session_repository.get_active_session(
                    event.vehicle_id,
                    session=session,
                )
                is not None
            ):
                raise ChargingSessionAlreadyActiveError(
                    "Vehicle already has an active charging session"
                ) from exc
            raise

        return {
            "session_id": event.session_id,
            "status": ChargingSessionStatus.ACTIVE.value,
            "duration_seconds": 0.0,
        }

    def update_progress(
        self,
        event: ChargingEvent,
        active_session: dict,
        session,
    ) -> dict:
        """Update battery and charging power measurements."""

        return self.transitions.update_progress(event, active_session, session)

    def pause(self, event: ChargingEvent, active_session: dict, session):
        return self.transitions.pause(event, active_session, session)

    def resume(self, event: ChargingEvent, active_session: dict, session):
        return self.transitions.resume(event, active_session, session)

    def finish(
        self,
        event: ChargingEvent,
        active_session: dict,
        session,
    ) -> dict:
        """Complete or interrupt a charging session."""

        if event.event_type == ChargingEventType.COMPLETED:
            status = ChargingSessionStatus.COMPLETED
        else:
            status = ChargingSessionStatus.INTERRUPTED

        if event.battery_percentage is None:
            raise InvalidChargingTransitionError(
                "Finishing requires the final battery percentage"
            )

        return self.transitions.close(
            event,
            active_session,
            status,
            session,
        )

    def disconnect(
        self,
        event: ChargingEvent,
        active_session: dict,
        session,
    ) -> dict:
        """Close the session as interrupted after disconnection."""

        return self.transitions.close(
            event,
            active_session,
            ChargingSessionStatus.INTERRUPTED,
            session,
        )
