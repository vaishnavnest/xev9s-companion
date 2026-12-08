import jwt
from backend.app.core.security import decode_access_token, decode_simulator_token
from backend.app.repositories.user_repository import UserRepository
from backend.app.repositories.vehicle_repository import VehicleRepository
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import (
    HTTPAuthorizationCredentials,
    HTTPBearer,
)

bearer_scheme = HTTPBearer(auto_error=False)


def get_current_user(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict:
    """Validate JWT and return the authenticated user's public data."""

    unauthorized = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or expired authentication token",
        headers={"WWW-Authenticate": "Bearer"},
    )

    if credentials is None:
        raise unauthorized

    try:
        payload = decode_access_token(credentials.credentials)
    except jwt.InvalidTokenError:
        raise unauthorized

    user_id = payload.get("sub")

    database = request.app.state.database
    users = UserRepository(database["users"])
    user = users.get_user_by_id(user_id)

    if not user or not user.get("is_active", False):
        raise unauthorized

    return {
        "id": str(user["_id"]),
        "email": user["email"],
        "full_name": user["full_name"],
        "is_active": user["is_active"],
        "created_at": user["created_at"],
    }


def get_current_simulator(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict:
    """Validate simulator JWT and return the active vehicle identity."""
    unauthorized = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or expired simulator token",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise unauthorized

    try:
        payload = decode_simulator_token(credentials.credentials)
    except jwt.InvalidTokenError:
        raise unauthorized

    vehicle_id = str(payload.get("sub", "")).strip()
    if not vehicle_id:
        raise unauthorized

    database = request.app.state.database
    vehicles = VehicleRepository(database["vehicles"], database["user_vehicles"])
    if vehicles.get_active_vehicle_by_id(vehicle_id) is None:
        raise unauthorized

    return {"role": "simulator", "vehicle_id": vehicle_id}


def get_state_access_principal(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict:
    """Authenticate either a user or a simulator for vehicle-state reads."""
    unauthorized = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or expired authentication token",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise unauthorized

    try:
        unverified = jwt.decode(
            credentials.credentials,
            options={"verify_signature": False},
        )
    except jwt.InvalidTokenError:
        raise unauthorized

    token_type = unverified.get("type") if isinstance(unverified, dict) else None
    if token_type == "simulator":
        return get_current_simulator(request, credentials)
    if token_type == "access":
        user = get_current_user(request, credentials)
        return {"role": "user", "id": user["id"]}
    raise unauthorized
