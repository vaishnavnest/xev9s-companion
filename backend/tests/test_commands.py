import pytest
from backend.app.core.exceptions import (
    MQTTUnavailableError,
    VehicleAccessDeniedError,
    VehicleNotActiveError,
    VehicleOfflineError,
)


def test_submit_command_success(commands_api, sample_command):
    client, service, _app = commands_api
    service.submit_command.return_value = sample_command

    response = client.post(
        "/vehicles/XEV9S-001/commands",
        json={"operation": "lock"},
    )

    assert response.status_code == 202
    assert response.json()["command_id"] == "command-123"
    service.submit_command.assert_called_once()


def test_submit_command_forwards_idempotency_key(commands_api, sample_command):
    client, service, _app = commands_api
    service.submit_command.return_value = sample_command

    response = client.post(
        "/vehicles/XEV9S-001/commands",
        json={"operation": "lock"},
        headers={"Idempotency-Key": "idem-123"},
    )

    assert response.status_code == 202
    assert service.submit_command.call_args.kwargs["idempotency_key"] == "idem-123"


@pytest.mark.parametrize(
    ("error", "expected_status"),
    [
        (VehicleAccessDeniedError("Access denied"), 403),
        (VehicleNotActiveError("Vehicle inactive"), 404),
        (VehicleOfflineError("Vehicle offline"), 409),
        (MQTTUnavailableError("MQTT unavailable"), 503),
    ],
)
def test_submit_command_errors(commands_api, error, expected_status):
    client, service, _app = commands_api
    service.submit_command.side_effect = error

    response = client.post(
        "/vehicles/XEV9S-001/commands",
        json={"operation": "lock"},
    )

    assert response.status_code == expected_status
    assert response.json()["detail"] == str(error)


def test_submit_command_invalid_request(commands_api):
    client, service, _app = commands_api

    response = client.post(
        "/vehicles/XEV9S-001/commands",
        json={"operation": "invalid"},
    )

    assert response.status_code == 422
    service.submit_command.assert_not_called()
