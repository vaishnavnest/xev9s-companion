
from datetime import UTC, datetime
from unittest.mock import MagicMock

import pytest
from backend.app.core.dependencies import get_current_user
from backend.app.repositories.vehicle_repository import VehicleRepository
from backend.app.routes import commands as command_routes
from backend.app.services.telemetry_service import TelemetryService
from fastapi import FastAPI
from fastapi.testclient import TestClient

USER_ID = "507f1f77bcf86cd799439011"
VEHICLE_ID = "XEV9S-001"
COMMAND_ID = "command-123"


@pytest.fixture
def commands_api(monkeypatch):
    service = MagicMock()
    app = FastAPI()
    app.include_router(command_routes.router)

    monkeypatch.setattr(command_routes, "get_command_service", lambda request: service)
    app.dependency_overrides[get_current_user] = lambda: {"id": USER_ID}

    with TestClient(app) as client:
        yield client, service, app


@pytest.fixture
def sample_command():
    return {
        "command_id": COMMAND_ID,
        "vehicle_id": VEHICLE_ID,
        "operation": "lock",
        "status": "submitted",
        "requested_at": datetime.now(UTC).isoformat(),
        "completed_at": None,
        "failure_reason": None,
    }


@pytest.fixture
def repositories():
    return MagicMock(), MagicMock()


@pytest.fixture
def telemetry_service(repositories):
    telemetry_repository, vehicle_repository = repositories
    return TelemetryService(telemetry_repository, vehicle_repository)

@pytest.fixture
def mock_collections():
    vehicles = MagicMock()
    associations = MagicMock()

    associations.find_one.return_value = None

    session = MagicMock()
    vehicles.database.client.start_session.return_value.__enter__.return_value = (
        session
    )

    return vehicles, associations


@pytest.fixture
def repo(mock_collections):
    vehicles, associations = mock_collections
    return VehicleRepository(vehicles, associations)
