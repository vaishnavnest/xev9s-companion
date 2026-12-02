import asyncio
from datetime import UTC, datetime
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from pymongo.errors import PyMongoError

from backend.app.main import lifespan
from backend.app.repositories.connectivity_repository import ConnectivityStatus
from backend.app.services.connectivity_monitor import ConnectivityMonitor
from backend.app.services.connectivity_service import (
    ConnectivityResult,
    ConnectivityTransition,
)


def _offline_result(vehicle_id: str) -> ConnectivityResult:
    now = datetime.now(UTC)
    return ConnectivityResult(
        vehicle_id=vehicle_id,
        status=ConnectivityStatus.OFFLINE,
        transition=ConnectivityTransition.BECAME_OFFLINE,
        last_communication_at=now,
        connectivity_changed_at=now,
    )


def test_monitor_detects_stale_and_skips_recent_vehicles():
    service = MagicMock()
    on_lost = MagicMock()
    service.get_stale_vehicles.return_value = [
        {"vehicle_id": "XEV9S-001"},
        {"vehicle_id": "XEV9S-002"},
    ]
    service.mark_vehicle_offline.side_effect = [
        _offline_result("XEV9S-001"),
        None,
    ]
    monitor = ConnectivityMonitor(service, on_connectivity_lost=on_lost)

    transitions = monitor.run_once()

    assert len(transitions) == 1
    assert transitions[0].vehicle_id == "XEV9S-001"
    on_lost.assert_called_once_with(transitions[0])


def test_monitor_transitions_vehicle_offline_only_once():
    service = MagicMock()
    on_lost = MagicMock()
    service.get_stale_vehicles.side_effect = [
        [{"vehicle_id": "XEV9S-001"}],
        [],
    ]
    service.mark_vehicle_offline.return_value = _offline_result("XEV9S-001")
    monitor = ConnectivityMonitor(service, on_connectivity_lost=on_lost)

    first = monitor.run_once()
    second = monitor.run_once()

    assert len(first) == 1
    assert second == []
    on_lost.assert_called_once()


def test_monitor_continues_after_individual_vehicle_failure():
    service = MagicMock()
    on_lost = MagicMock()
    service.get_stale_vehicles.return_value = [
        {"vehicle_id": "XEV9S-001"},
        {"vehicle_id": "XEV9S-002"},
    ]
    service.mark_vehicle_offline.side_effect = [
        PyMongoError("write failed"),
        _offline_result("XEV9S-002"),
    ]
    monitor = ConnectivityMonitor(service, on_connectivity_lost=on_lost)

    transitions = monitor.run_once()

    assert [item.vehicle_id for item in transitions] == ["XEV9S-002"]
    on_lost.assert_called_once()


def test_monitor_handles_query_database_error():
    service = MagicMock()
    service.get_stale_vehicles.side_effect = PyMongoError("query failed")
    monitor = ConnectivityMonitor(service)

    assert monitor.run_once() == []


@pytest.mark.anyio
async def test_monitor_prevents_duplicate_tasks_and_stops_cleanly():
    service = MagicMock()
    service.get_stale_vehicles.return_value = []
    monitor = ConnectivityMonitor(service, interval_seconds=0.05)

    monitor.start()
    first_task = monitor._task
    monitor.start()

    assert monitor.is_running is True
    assert monitor._task is first_task
    await asyncio.sleep(0.02)

    await monitor.stop()

    assert monitor.is_running is False
    assert monitor._task is None


@pytest.mark.anyio
async def test_lifespan_starts_and_stops_connectivity_monitor():
    fake_app = MagicMock()
    mock_db = MagicMock()
    mock_monitor = MagicMock()
    mock_monitor.stop = AsyncMock()
    mock_sub = MagicMock()

    with (
        patch("backend.app.main.connect_to_database", return_value=mock_db),
        patch("backend.app.main.ensure_database_indexes"),
        patch(
            "backend.app.main.create_connectivity_runtime",
            return_value=(MagicMock(), mock_monitor, MagicMock()),
        ),
        patch("backend.app.main.MQTTSubscriber", return_value=mock_sub),
        patch("backend.app.main.CommandTimeoutManager"),
        patch("backend.app.main.GeocodingService"),
        patch("backend.app.main.close_database_connection") as mock_close,
    ):
        async with lifespan(fake_app):
            mock_monitor.start.assert_called_once()
            assert fake_app.state.connectivity_monitor is mock_monitor

        mock_monitor.stop.assert_awaited_once()
        mock_close.assert_called_once()
