from backend.app.models.user_preferences import document_to_preferences_payload
from backend.app.repositories.user_preferences_repository import (
    UserPreferencesRepository,
)
from backend.app.repositories.user_repository import UserRepository
from backend.app.schemas.user import UserProfileResponse, UserProfileUpdate
from backend.app.schemas.user_preferences import UserPreferencesPayload


class UserService:
    """Handles user profile retrieval/updates and application preferences."""

    def __init__(
        self,
        users: UserRepository,
        preferences: UserPreferencesRepository,
    ) -> None:
        self.users = users
        self.preferences = preferences

    @staticmethod
    def _to_profile_response(user: dict, user_id: str | None = None) -> UserProfileResponse:
        return UserProfileResponse(
            userId=user_id or str(user["_id"]),
            name=user["full_name"],
            email=user["email"],
            createdAt=user["created_at"],
        )

    def get_profile(self, current_user: dict) -> UserProfileResponse:
        """Return the authenticated user's profile."""
        return self._to_profile_response(
            current_user,
            user_id=current_user["id"],
        )

    def update_profile(
        self,
        user_id: str,
        payload: UserProfileUpdate,
    ) -> UserProfileResponse:
        """Update the authenticated user's display name."""
        updated = self.users.update_user_name(user_id, payload.name)
        if updated is None:
            raise ValueError("User account not found")
        return self._to_profile_response(updated)

    def get_preferences(self, user_id: str) -> UserPreferencesPayload:
        """Return saved preferences or defaults if none have been saved."""
        document = self.preferences.get_preferences(user_id)
        return document_to_preferences_payload(document)

    def update_preferences(
        self,
        user_id: str,
        payload: UserPreferencesPayload,
    ) -> UserPreferencesPayload:
        """Persist and return updated user preferences."""
        document = self.preferences.upsert_preferences(user_id, payload)
        return document_to_preferences_payload(document)
