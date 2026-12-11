import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.core.exceptions import (
    VehicleAccessDeniedError,
    VehicleNotActiveError,
)
from backend.app.schemas.command import CommandListResponse, CommandResponse
from backend.app.schemas.trip import Pagination


def test_get_command_history(commands_api, sample_command):
    client, service, _app = commands_api
    service.list_commands.return_value = CommandListResponse(
        items=[CommandResponse.model_validate(sample_command)],
        pagination=Pagination(page=1, page_size=20, total_items=1, total_pages=1),
    )

    response = client.get(
        "/vehicles/XEV9S-001/commands?page=1&pageSize=10&sort=-requestedAt&status=SUBMITTED&commandType=LOCK"
    )

    assert response.status_code == 200
    body = response.json()
    assert len(body["items"]) == 1
    assert body["items"][0]["command_id"] == "command-123"
    assert body["pagination"]["total_items"] == 1
    service.list_commands.assert_called_once_with(
        user_id="507f1f77bcf86cd799439011",
        vehicle_id="XEV9S-001",
        page=1,
        page_size=10,
        sort="-requestedAt",
        status="SUBMITTED",
        command_type="LOCK",
        from_time=None,
        to_time=None,
    )


def test_get_command_history_empty(commands_api):
    client, service, _app = commands_api
    service.list_commands.return_value = CommandListResponse(
        items=[],
        pagination=Pagination(page=1, page_size=20, total_items=0, total_pages=0),
    )

    response = client.get("/vehicles/XEV9S-001/commands")

    assert response.status_code == 200
    assert response.json()["items"] == []
    assert response.json()["pagination"]["total_items"] == 0


def test_get_single_command(commands_api, sample_command):
    client, service, _app = commands_api
    service.get_command.return_value = sample_command

    response = client.get("/vehicles/XEV9S-001/commands/command-123")

    assert response.status_code == 200
    assert response.json()["command_id"] == "command-123"


def test_get_single_command_not_found(commands_api):
    client, service, _app = commands_api
    service.get_command.return_value = None

    response = client.get("/vehicles/XEV9S-001/commands/command-123")

    assert response.status_code == 404
    assert response.json()["detail"] == "Command not found"


@pytest.mark.parametrize(
    ("error", "expected_status"),
    [
        (VehicleAccessDeniedError("Access denied"), 403),
        (VehicleNotActiveError("Vehicle inactive"), 404),
    ],
)
def test_get_command_errors(commands_api, error, expected_status):
    client, service, _app = commands_api
    service.get_command.side_effect = error

    response = client.get("/vehicles/XEV9S-001/commands/command-123")

    assert response.status_code == expected_status


def test_unauthenticated_command_request(commands_api):
    client, service, app = commands_api
    app.dependency_overrides.pop(get_current_user)

    response = client.get("/vehicles/XEV9S-001/commands")

    assert response.status_code == 401
    service.get_commands.assert_not_called()
