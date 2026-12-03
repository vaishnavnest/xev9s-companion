from datetime import datetime
from typing import Annotated

from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    MQTTUnavailableError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
    VehicleOfflineError,
)
from backend.app.schemas.command import (
    CommandListResponse,
    CommandRequest,
    CommandResponse,
)
from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, status

router = APIRouter(
    prefix="/vehicles/{vehicle_id}/commands",
    tags=["Vehicle Commands"],
)


def get_command_service(request: Request):
    """Retrieve the command service initialized by the application."""

    return request.app.state.command_service


def handle_command_error(error: Exception) -> None:
    """Translate command service exceptions into HTTP responses."""

    if isinstance(error, VehicleAccessDeniedError):
        code = status.HTTP_403_FORBIDDEN
    elif isinstance(error, VehicleNotActiveError):
        code = status.HTTP_404_NOT_FOUND
    elif isinstance(error, VehicleOfflineError):
        code = status.HTTP_409_CONFLICT
    elif isinstance(error, MQTTUnavailableError):
        code = status.HTTP_503_SERVICE_UNAVAILABLE
    elif isinstance(error, ValueError):
        code = status.HTTP_400_BAD_REQUEST
    else:
        raise error

    raise HTTPException(
        status_code=code,
        detail=str(error),
    ) from error


@router.post(
    "",
    response_model=CommandResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def submit_vehicle_command(
    vehicle_id: str,
    data: CommandRequest,
    request: Request,
    idempotency_key: Annotated[str | None, Header(alias="Idempotency-Key")] = None,
    current_user: dict = Depends(get_current_user),
):
    """Submit a remote command to an associated vehicle."""

    service = get_command_service(request)

    try:
        return service.submit_command(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            request=data,
            idempotency_key=idempotency_key,
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        VehicleOfflineError,
        MQTTUnavailableError,
        ValueError,
    ) as error:
        handle_command_error(error)


@router.get(
    "",
    response_model=CommandListResponse,
)
def get_vehicle_commands(
    vehicle_id: str,
    request: Request,
    page: Annotated[int, Query(ge=1)] = 1,
    page_size: Annotated[int | None, Query(ge=1, le=100)] = None,
    page_size_camel: Annotated[int | None, Query(alias="pageSize", ge=1, le=100)] = None,
    sort: Annotated[str, Query()] = "-requested_at",
    status_filter: Annotated[str | None, Query(alias="status")] = None,
    command_type: Annotated[str | None, Query()] = None,
    command_type_camel: Annotated[str | None, Query(alias="commandType")] = None,
    from_time: Annotated[datetime | None, Query(alias="from")] = None,
    to_time: Annotated[datetime | None, Query(alias="to")] = None,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve paginated, filtered command history for an associated vehicle."""

    service = get_command_service(request)
    resolved_page_size = (
        page_size_camel if page_size_camel is not None else (page_size if page_size is not None else 20)
    )
    resolved_command_type = (
        command_type_camel if command_type_camel is not None else command_type
    )

    try:
        return service.list_commands(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            page=page,
            page_size=resolved_page_size,
            sort=sort,
            status=status_filter,
            command_type=resolved_command_type,
            from_time=from_time,
            to_time=to_time,
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        ValueError,
    ) as error:
        handle_command_error(error)


@router.get(
    "/{command_id}",
    response_model=CommandResponse,
)
def get_vehicle_command(
    vehicle_id: str,
    command_id: str,
    request: Request,
    current_user: dict = Depends(get_current_user),
):
    """Retrieve one command belonging to an associated vehicle."""

    service = get_command_service(request)

    try:
        command = service.get_command(
            user_id=current_user["id"],
            vehicle_id=vehicle_id,
            command_id=command_id,
        )
    except (
        VehicleAccessDeniedError,
        VehicleNotActiveError,
        ValueError,
    ) as error:
        handle_command_error(error)

    if command is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Command not found",
        )

    return command
