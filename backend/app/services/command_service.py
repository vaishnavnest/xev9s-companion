
import math
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from backend.app.core.exceptions import (
    MQTTUnavailableError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.repositories.command_repository import (
    CommandRepository,
)
from backend.app.repositories.telemetry_repository import (
    TelemetryRepository,
)
from backend.app.repositories.vehicle_repository import (
    VehicleRepository,
)
from backend.app.schemas.command import (
    CommandListResponse,
    CommandRequest,
    CommandResponse,
    CommandStatus,
    RemoteOperation,
)
from backend.app.schemas.trip import Pagination
from backend.app.services.command_timeout_manager import (
    CommandTimeoutManager,
)
from backend.app.services.command_validation import ensure_vehicle_online
from backend.app.services.connectivity_service import ConnectivityService


class CommandService:
    """Manage remote vehicle command submission and retrieval."""

    def __init__(
        self,
        command_repository: CommandRepository,
        vehicle_repository: VehicleRepository,
        telemetry_repository: TelemetryRepository,
        publish_command: Callable[[str, dict[str, Any]], None],
        timeout_manager: CommandTimeoutManager | None = None,
        connectivity_service: ConnectivityService | None = None,
    ) -> None:
        self.command_repository = command_repository
        self.vehicle_repository = vehicle_repository
        self.telemetry_repository = telemetry_repository
        self.publish_command = publish_command
        self.timeout_manager = timeout_manager
        self.connectivity_service = connectivity_service

    def _validate_vehicle_access(
        self,
        user_id: str,
        vehicle_id: str,
    ) -> str:
        """Validate vehicle identity, ownership and active status."""

        normalized_id = vehicle_id.strip()

        if not normalized_id:
            raise ValueError("Vehicle identifier cannot be empty")

        if not self.vehicle_repository.is_vehicle_associated_with_user(
            user_id,
            normalized_id,
        ):
            raise VehicleAccessDeniedError(
                "You do not have access to this vehicle"
            )

        if self.vehicle_repository.get_active_vehicle_by_id(
            normalized_id
        ) is None:
            raise VehicleNotActiveError(
                "Vehicle is not registered or active"
            )

        return normalized_id

    def _ensure_vehicle_online(self, vehicle_id: str) -> None:
        """Reject vehicles without sufficiently recent telemetry."""

        ensure_vehicle_online(
            self.telemetry_repository,
            vehicle_id,
            connectivity_service=self.connectivity_service,
        )

    def submit_command(
        self,
        user_id: str,
        vehicle_id: str,
        request: CommandRequest,
        idempotency_key: str | None = None,
    ) -> dict:
        """Validate, persist and dispatch a remote vehicle command."""

        normalized_id = self._validate_vehicle_access(
            user_id,
            vehicle_id,
        )
        normalized_key = (
            idempotency_key.strip()
            if isinstance(idempotency_key, str) and idempotency_key.strip()
            else None
        )
        if normalized_key is not None:
            existing = self.command_repository.get_by_idempotency_key(
                user_id, normalized_id, normalized_key
            )
            if existing is not None:
                return existing

        self._ensure_vehicle_online(normalized_id)

        if normalized_key is not None:
            command = self.command_repository.create_command(
                user_id,
                normalized_id,
                request,
                idempotency_key=normalized_key,
            )
        else:
            command = self.command_repository.create_command(
                user_id,
                normalized_id,
                request,
            )

        payload = {
            "command_id": command["command_id"],
            "vehicle_id": normalized_id,
            "operation": request.operation.value.upper(),
        }

        if self.timeout_manager is not None:
            self.timeout_manager.start(
                command["command_id"],
                normalized_id,
            )

        try:
            self.publish_command(normalized_id, payload)
        except MQTTUnavailableError:
            if self.timeout_manager is not None:
                self.timeout_manager.cancel(command["command_id"])

            self.command_repository.update_command_result(
                command["command_id"],
                normalized_id,
                CommandStatus.FAILED,
                datetime.now(UTC),
                "Command could not be dispatched",
            )
            raise

        return command

    def get_commands(
        self,
        user_id: str,
        vehicle_id: str,
    ) -> list[dict]:
        """Retrieve command history after verifying vehicle access."""

        normalized_id = self._validate_vehicle_access(
            user_id,
            vehicle_id,
        )

        return self.command_repository.get_vehicle_commands(
            normalized_id,
            user_id,
        )

    def list_commands(
        self,
        user_id: str,
        vehicle_id: str,
        page: int = 1,
        page_size: int = 20,
        sort: str = "-requested_at",
        status: str | None = None,
        command_type: str | None = None,
        from_time: datetime | None = None,
        to_time: datetime | None = None,
    ) -> CommandListResponse:
        """Retrieve paginated, filtered, sorted command history."""

        normalized_id = self._validate_vehicle_access(
            user_id,
            vehicle_id,
        )
        if from_time is not None and to_time is not None and from_time > to_time:
            raise ValueError("'from' must be earlier than or equal to 'to'")

        normalized_status: str | None = None
        if status is not None and status.strip():
            try:
                normalized_status = CommandStatus(status.strip().lower()).value
            except ValueError as error:
                raise ValueError(f"Unsupported command status: {status}") from error

        normalized_operation: str | None = None
        if command_type is not None and command_type.strip():
            try:
                normalized_operation = RemoteOperation(
                    command_type.strip().lower()
                ).value
            except ValueError as error:
                raise ValueError(
                    f"Unsupported command type: {command_type}"
                ) from error

        items, total_items = self.command_repository.list_vehicle_commands(
            vehicle_id=normalized_id,
            user_id=user_id,
            page=page,
            page_size=page_size,
            sort=sort,
            status_filter=normalized_status,
            operation_filter=normalized_operation,
            from_time=from_time,
            to_time=to_time,
        )
        total_pages = math.ceil(total_items / page_size) if total_items > 0 else 0
        return CommandListResponse(
            items=[CommandResponse.model_validate(item) for item in items],
            pagination=Pagination(
                page=page,
                page_size=page_size,
                total_items=total_items,
                total_pages=total_pages,
            ),
        )

    def get_command(
        self,
        user_id: str,
        vehicle_id: str,
        command_id: str,
    ) -> dict | None:
        """Retrieve one command after verifying vehicle access."""

        normalized_id = self._validate_vehicle_access(
            user_id,
            vehicle_id,
        )

        return self.command_repository.get_command(
            normalized_id,
            command_id,
            user_id,
        )
