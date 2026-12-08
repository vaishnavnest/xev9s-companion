from backend.app.core.dependencies import (
    get_current_simulator,
    get_state_access_principal,
)
from backend.app.core.exceptions import (
    StaleStateVersionError,
    StateHashConflictError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
    VehicleStateNotFoundError,
)
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.repositories.vehicle_state_repository import (
    VehicleStateRepository,
)
from backend.app.schemas.vehicle_state import (
    VehicleStateResponse,
    VehicleStateUpsertRequest,
)
from backend.app.services.vehicle_state_service import VehicleStateService
from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.responses import JSONResponse

router = APIRouter(prefix="/vehicles", tags=["Vehicle State"])


def get_vehicle_state_service(request: Request) -> VehicleStateService:
    """Build vehicle-state service using the application database."""
    database = request.app.state.database
    return VehicleStateService(
        vehicle_state_repository=VehicleStateRepository(database["vehicle_states"]),
        vehicle_repository=VehicleRepository(
            database["vehicles"], database["user_vehicles"]
        ),
    )


def _conflict_response(code: str, message: str) -> JSONResponse:
    return JSONResponse(
        status_code=status.HTTP_409_CONFLICT,
        content={
            "success": False,
            "error": {"code": code, "message": message},
            "detail": message,
        },
    )


@router.get("/{vehicle_id}/state", response_model=VehicleStateResponse)
def get_vehicle_state(
    vehicle_id: str,
    request: Request,
    principal: dict = Depends(get_state_access_principal),
):
    """Retrieve latest persisted state for an active vehicle."""
    service = get_vehicle_state_service(request)
    try:
        return service.get_vehicle_state(
            vehicle_id=vehicle_id,
            user_id=principal.get("id") if principal.get("role") == "user" else None,
            simulator_vehicle_id=(
                principal.get("vehicle_id")
                if principal.get("role") == "simulator"
                else None
            ),
        )
    except VehicleNotActiveError as error:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, detail=str(error)
        ) from error
    except VehicleAccessDeniedError as error:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, detail=str(error)
        ) from error
    except VehicleStateNotFoundError as error:
        return JSONResponse(
            status_code=status.HTTP_404_NOT_FOUND,
            content={
                "success": False,
                "error": {"code": "VEHICLE_STATE_NOT_FOUND", "message": str(error)},
                "detail": str(error),
            },
        )
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(error)
        ) from error


@router.put("/{vehicle_id}/state", response_model=VehicleStateResponse)
def upsert_vehicle_state(
    vehicle_id: str,
    data: VehicleStateUpsertRequest,
    request: Request,
    simulator: dict = Depends(get_current_simulator),
):
    """Persist latest vehicle state from an authenticated vehicle simulator."""
    service = get_vehicle_state_service(request)
    try:
        saved, _ = service.upsert_vehicle_state(
            vehicle_id=vehicle_id,
            payload=data,
            simulator_vehicle_id=simulator["vehicle_id"],
        )
        return saved
    except (VehicleNotActiveError, VehicleAccessDeniedError) as error:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, detail=str(error)
        ) from error
    except StaleStateVersionError as error:
        return _conflict_response("STALE_STATE_VERSION", str(error))
    except StateHashConflictError as error:
        return _conflict_response("STATE_HASH_CONFLICT", str(error))
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(error)
        ) from error
