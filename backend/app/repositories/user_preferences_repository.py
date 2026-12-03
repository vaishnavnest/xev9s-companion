from datetime import UTC, datetime

from backend.app.models.user_preferences import create_user_preferences_document
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.user_preferences import UserPreferencesPayload
from pymongo import ReturnDocument
from pymongo.collection import Collection


class UserPreferencesRepository:
    """Handles MongoDB operations for per-user application preferences."""

    def __init__(self, collection: Collection):
        self.collection = collection

    def get_preferences(self, user_id: str) -> dict | None:
        """Retrieve saved preferences for a user, or None if not yet set."""
        return self.collection.find_one(
            {"user_id": user_id.strip()},
            {"_id": 0},
        )

    def upsert_preferences(
        self,
        user_id: str,
        preferences: UserPreferencesPayload,
    ) -> dict:
        """Create or replace application preferences for a user."""
        normalized_user_id = user_id.strip()
        document = create_user_preferences_document(
            normalized_user_id,
            preferences,
        )
        now = datetime.now(UTC)

        return self.collection.find_one_and_update(
            {"user_id": normalized_user_id},
            {
                "$set": {
                    key: value
                    for key, value in document.items()
                    if key not in {"user_id", "created_at"}
                },
                "$setOnInsert": {
                    "user_id": normalized_user_id,
                    "created_at": now,
                },
            },
            upsert=True,
            return_document=ReturnDocument.AFTER,
        )

    def is_event_enabled(
        self,
        user_id: str,
        event_type: NotificationEventType,
    ) -> bool:
        """Return whether a notification event is enabled for the user."""
        doc = self.get_preferences(user_id)
        if not doc:
            return True
        notifications = doc.get("notifications")
        if not isinstance(notifications, dict):
            return True
        enabled = notifications.get("enabled_types")
        if not isinstance(enabled, list):
            return True
        return event_type.value in enabled
