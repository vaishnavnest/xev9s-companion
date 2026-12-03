from backend.app.core.dependencies import get_current_user
from backend.app.repositories.user_preferences_repository import (
    UserPreferencesRepository,
)
from backend.app.repositories.user_repository import UserRepository
from backend.app.schemas.user import UserProfileResponse, UserProfileUpdate
from backend.app.schemas.user_preferences import UserPreferencesPayload
from backend.app.services.user_service import UserService
from fastapi import APIRouter, Depends, HTTPException, Request, status

router = APIRouter(prefix="/users", tags=["Users"])


def get_user_service(request: Request) -> UserService:
    """Build UserService using the application database."""
    database = request.app.state.database
    return UserService(
        users=UserRepository(database["users"]),
        preferences=UserPreferencesRepository(database["user_preferences"]),
    )


@router.get("/me", response_model=UserProfileResponse)
def get_my_profile(
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve the authenticated user's profile."""
    service = get_user_service(request)
    return service.get_profile(current_user)


@router.patch("/me", response_model=UserProfileResponse)
def update_my_profile(
    data: UserProfileUpdate,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Update the authenticated user's display name."""
    service = get_user_service(request)
    try:
        return service.update_profile(current_user["id"], data)
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(error),
        ) from error


@router.get("/me/preferences", response_model=UserPreferencesPayload)
def get_my_preferences(
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve the authenticated user's application preferences."""
    service = get_user_service(request)
    return service.get_preferences(current_user["id"])


@router.put("/me/preferences", response_model=UserPreferencesPayload)
def update_my_preferences(
    data: UserPreferencesPayload,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Replace the authenticated user's application preferences."""
    service = get_user_service(request)
    return service.update_preferences(current_user["id"], data)
