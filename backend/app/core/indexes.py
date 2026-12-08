from backend.app.schemas.charging_session import ChargingSessionStatus
from pymongo import ASCENDING, DESCENDING


def ensure_database_indexes(database) -> None:
    """Create required indexes for application collections."""

    database["users"].create_index(
        [("email", ASCENDING)],
        unique=True,
        name="uq_users_email",
    )

    database["sessions"].create_index(
        [("refresh_token_hash", ASCENDING)],
        unique=True,
        name="uq_sessions_refresh_token",
    )

    database["vehicles"].create_index(
        [("vehicle_id", ASCENDING)],
        unique=True,
        name="uq_vehicles_vehicle_id",
    )

    database["user_vehicles"].create_index(
        [
            ("user_id", ASCENDING),
            ("vehicle_id", ASCENDING),
        ],
        unique=True,
        name="uq_user_vehicles_association",
    )

    database["user_vehicles"].create_index(
        [
            ("user_id", ASCENDING),
            ("associated_at", DESCENDING),
        ],
        name="idx_user_vehicles_associated_at",
    )

    database["vehicle_telemetry"].create_index(
        [
            ("vehicle_id", ASCENDING),
            ("timestamp", DESCENDING),
        ],
        name="idx_vehicle_telemetry_vehicle_timestamp",
    )

    database["vehicle_telemetry"].create_index(
        [
            ("vehicle_id", ASCENDING),
            ("event_id", ASCENDING),
        ],
        unique=True,
        partialFilterExpression={"event_id": {"$type": "string"}},
        name="uq_vehicle_telemetry_vehicle_event_id",
    )

    database["vehicle_states"].create_index(
        [("vehicle_id", ASCENDING)],
        unique=True,
        name="uq_vehicle_states_vehicle_id",
    )

    database["commands"].create_index(
        [("command_id", ASCENDING)],
        unique=True,
        name="uq_commands_command_id",
    )

    database["commands"].create_index(
        [
            ("vehicle_id", ASCENDING),
            ("requested_at", DESCENDING),
        ],
        name="idx_commands_vehicle_history",
    )

    database["commands"].create_index(
        [
            ("user_id", ASCENDING),
            ("vehicle_id", ASCENDING),
        ],
        name="idx_commands_user_vehicle",
    )

    database["commands"].create_index(
        [
            ("user_id", ASCENDING),
            ("vehicle_id", ASCENDING),
            ("requested_at", DESCENDING),
        ],
        name="idx_commands_user_vehicle_requested",
    )

    database["commands"].create_index(
        [
            ("user_id", ASCENDING),
            ("vehicle_id", ASCENDING),
            ("idempotency_key", ASCENDING),
        ],
        unique=True,
        partialFilterExpression={"idempotency_key": {"$type": "string"}},
        name="uq_commands_user_vehicle_idempotency_key",
    )

    database["charging_preferences"].create_index(
        [("vehicle_id", ASCENDING)],
        unique=True,
        name="uq_charging_preferences_vehicle",
    )

    database["charging_sessions"].create_index(
        [("session_id", ASCENDING)],
        unique=True,
        name="uq_charging_sessions_session_id",
    )

    database["charging_sessions"].create_index(
        [("vehicle_id", ASCENDING), ("started_at", DESCENDING)],
        name="idx_charging_sessions_vehicle_history",
    )

    database["charging_sessions"].create_index(
        [("vehicle_id", ASCENDING)],
        unique=True,
        partialFilterExpression={
            "status": {
                "$in": [
                    ChargingSessionStatus.ACTIVE.value,
                    ChargingSessionStatus.PAUSED.value,
                ]
            }
        },
        name="uq_charging_sessions_active_vehicle",
    )

    database["charging_events"].create_index(
        [("event_id", ASCENDING)], unique=True, name="uq_charging_events_event_id"
    )
    database["charging_events"].create_index(
        [("vehicle_id", ASCENDING), ("timestamp", DESCENDING)],
        name="idx_charging_events_vehicle_timestamp",
    )

    database["trips"].create_index(
        [("trip_id", ASCENDING)], unique=True, name="uq_trips_trip_id"
    )
    database["trips"].create_index(
        [("vehicle_id", ASCENDING)],
        unique=True,
        partialFilterExpression={"status": "ongoing"},
        name="uq_trips_active_vehicle",
    )
    database["trips"].create_index(
        [("vehicle_id", ASCENDING), ("started_at", DESCENDING)],
        name="idx_trips_vehicle_history",
    )

    database["notifications"].create_index(
        [("notification_id", ASCENDING)],
        unique=True,
        name="uq_notifications_notification_id",
    )
    database["notifications"].create_index(
        [("user_id", ASCENDING), ("dedup_key", ASCENDING)],
        unique=True,
        name="uq_notifications_user_dedup_key",
    )
    database["notifications"].create_index(
        [("user_id", ASCENDING), ("created_at", DESCENDING)],
        name="idx_notifications_user_created",
    )
    database["notifications"].create_index(
        [("user_id", ASCENDING), ("vehicle_id", ASCENDING), ("created_at", DESCENDING)],
        name="idx_notifications_user_vehicle_created",
    )

    database["reports"].create_index(
        [("report_id", ASCENDING)], unique=True, name="uq_reports_report_id"
    )

    database["reports"].create_index(
        [("user_id", ASCENDING), ("requested_at", DESCENDING)],
        name="idx_reports_user_requested",
    )

    database["reports"].create_index(
        [("user_id", ASCENDING), ("vehicle_id", ASCENDING), ("requested_at", DESCENDING)],
        name="idx_reports_user_vehicle_requested",
    )

    database["user_preferences"].create_index(
        [("user_id", ASCENDING)], unique=True, name="uq_user_preferences_user_id"
    )
