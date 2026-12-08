from backend.app.core.dependencies import get_current_user
from backend.app.core.security import create_simulator_token, verify_simulator_secret
from backend.app.repositories.session_repository import SessionRepository
from backend.app.repositories.user_repository import UserRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.schemas.user import (
    RefreshTokenRequest,
    TokenResponse,
    UserCreate,
    UserLogin,
    UserResponse,
)
from backend.app.schemas.vehicle_state import (
    SimulatorAuthRequest,
    SimulatorTokenResponse,
)
from backend.app.services.auth_service import AuthService
from fastapi import APIRouter, Depends, HTTPException, Request, status

router = APIRouter(prefix="/auth", tags=["Authentication"])


def get_auth_service(request: Request) -> AuthService:
    """Build authentication service using the app database."""

    database = request.app.state.database

    return AuthService(
        users=UserRepository(database["users"]),
        sessions=SessionRepository(database["sessions"]),
    )


@router.post(
    "/register",
    response_model=UserResponse,
    status_code=status.HTTP_201_CREATED,
)
def register_user(data: UserCreate, request: Request):
    service = get_auth_service(request)

    try:
        return service.register(
            email=data.email,
            password=data.password,
            full_name=data.full_name,
        )
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=str(error),
        ) from error


@router.post("/login", response_model=TokenResponse)
def login_user(data: UserLogin, request: Request):
    service = get_auth_service(request)

    try:
        return service.login(
            email=data.email,
            password=data.password,
        )
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
            headers={"WWW-Authenticate": "Bearer"},
        ) from error


@router.post("/refresh", response_model=TokenResponse)
def refresh_access_token(
    data: RefreshTokenRequest,
    request: Request,
):
    service = get_auth_service(request)

    try:
        return service.refresh(data.refresh_token)
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
        ) from error


@router.post("/logout")
def logout_user(data: RefreshTokenRequest, request: Request):
    service = get_auth_service(request)

    revoked = service.logout(data.refresh_token)

    if not revoked:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or already revoked refresh token",
        )

    return {"message": "Logged out successfully"}


@router.get("/me", response_model=UserResponse)
def get_my_profile(
    current_user: dict = Depends(get_current_user),
):
    return current_user


@router.post("/simulator/token", response_model=SimulatorTokenResponse)
def issue_simulator_token(data: SimulatorAuthRequest, request: Request):
    """Authenticate a vehicle simulator and issue a vehicle-scoped token."""
    if not verify_simulator_secret(data.simulator_secret):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid simulator credentials",
            headers={"WWW-Authenticate": "Bearer"},
        )

    database = request.app.state.database
    vehicles = VehicleRepository(database["vehicles"], database["user_vehicles"])
    if vehicles.get_active_vehicle_by_id(data.vehicle_id) is None:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Vehicle is not registered or active",
        )

    return {
        "access_token": create_simulator_token(data.vehicle_id),
        "token_type": "bearer",
        "vehicle_id": data.vehicle_id,
    }
