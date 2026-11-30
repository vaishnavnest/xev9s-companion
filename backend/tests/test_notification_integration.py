from datetime import UTC, datetime
from unittest.mock import MagicMock

from backend.app.schemas.charging_event import ChargingEventType
from backend.app.schemas.command import CommandStatus
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.notification_runtime import (
    wrap_charging_callback,
    wrap_command_callback,
    wrap_trip_callback,
)
from backend.app.services.telemetry_service import TelemetryService


def test_wrap_charging_callback_maps_qualifying_events():
    ws_cb = MagicMock()
    notif_service = MagicMock()
    wrapped = wrap_charging_callback(ws_cb, notif_service)
    ts = datetime.now(UTC).isoformat()

    for ev_type in (
        ChargingEventType.CHARGING_STARTED.value,
        ChargingEventType.COMPLETED.value,
        ChargingEventType.INTERRUPTED.value,
        ChargingEventType.DISCONNECTED.value,
        ChargingEventType.CHARGING_PROGRESS.value,
    ):
        wrapped(
            {
                "vehicle_id": "XEV-001",
                "event": {
                    "event_id": f"e-{ev_type}",
                    "session_id": "sess-1",
                    "event_type": ev_type,
                    "timestamp": ts,
                },
            }
        )

    assert ws_cb.call_count == 5
    assert notif_service.notify_vehicle_event.call_count == 4
    interrupted_keys = [
        call.kwargs["dedup_key"]
        for call in notif_service.notify_vehicle_event.call_args_list[2:4]
    ]
    assert interrupted_keys == [
        "charging_interrupted:sess-1",
        "charging_interrupted:sess-1",
    ]


def test_wrap_trip_callback_emits_trip_completed():
    ws_cb = MagicMock()
    notif_service = MagicMock()
    wrapped = wrap_trip_callback(ws_cb, notif_service)
    ended_at = datetime.now(UTC)

    wrapped(
        {
            "trip_id": "trp-1",
            "vehicle_id": "XEV-001",
            "ended_at": ended_at,
            "distance_km": 15.2,
        }
    )

    ws_cb.assert_called_once()
    notif_service.notify_vehicle_event.assert_called_once()
    kwargs = notif_service.notify_vehicle_event.call_args.kwargs
    assert kwargs["event_type"] == NotificationEventType.TRIP_COMPLETED
    assert kwargs["dedup_key"] == "trip_completed:trp-1"


def test_wrap_command_callback_notifies_only_failed_or_timed_out_to_initiator():
    ws_cb = MagicMock()
    notif_service = MagicMock()
    cmd_repo = MagicMock()
    cmd_repo.get_command_for_response.return_value = {"user_id": "user-99"}
    wrapped = wrap_command_callback(ws_cb, notif_service, cmd_repo)
    now = datetime.now(UTC)

    wrapped(
        {
            "command_id": "c-ok",
            "vehicle_id": "XEV-001",
            "operation": "unlock",
            "status": CommandStatus.SUCCEEDED.value,
            "completed_at": now,
        }
    )
    notif_service.notify_user_event.assert_not_called()

    wrapped(
        {
            "command_id": "c-fail",
            "vehicle_id": "XEV-001",
            "operation": "lock",
            "status": CommandStatus.FAILED.value,
            "completed_at": now,
            "failure_reason": "Door open",
        }
    )
    wrapped(
        {
            "command_id": "c-to",
            "vehicle_id": "XEV-001",
            "operation": "lock",
            "status": CommandStatus.TIMED_OUT.value,
            "completed_at": now,
        }
    )
    assert notif_service.notify_user_event.call_count == 2
    assert (
        notif_service.notify_user_event.call_args_list[0].kwargs["user_id"]
        == "user-99"
    )
    assert (
        notif_service.notify_user_event.call_args_list[1].kwargs["event_type"]
        == NotificationEventType.COMMAND_TIMED_OUT
    )


def test_telemetry_service_evaluator_error_does_not_break_persistence():
    telemetry_repo = MagicMock()
    telemetry_repo.get_latest_telemetry.return_value = {"battery_percentage": 50.0}
    telemetry_repo.save_telemetry.return_value = {"vehicle_id": "XEV-001"}
    vehicle_repo = MagicMock()
    vehicle_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV-001"}
    evaluator = MagicMock(side_effect=RuntimeError("boom"))

    service = TelemetryService(
        telemetry_repo, vehicle_repo, on_telemetry_ingested=evaluator
    )
    payload = TelemetryPayload(
        vehicle_id="XEV-001",
        timestamp=datetime.now(UTC),
        battery_percentage=49.0,
        estimated_range_km=200.0,
        speed_kph=0.0,
        odometer_km=100.0,
        operating_state="parked",
        is_locked=True,
        charging_status="disconnected",
        charging_power_kw=0.0,
        cabin_preconditioning_active=False,
    )

    saved = service.ingest_telemetry(payload)
    assert saved == {"vehicle_id": "XEV-001"}
    telemetry_repo.save_telemetry.assert_called_once()


def test_ws_callback_failures_do_not_block_notifications():
    ws_cb = MagicMock(side_effect=RuntimeError("ws down"))
    notif_service = MagicMock()
    cmd_repo = MagicMock()
    cmd_repo.get_command_for_response.return_value = {"user_id": "user-1"}
    now = datetime.now(UTC)

    wrap_charging_callback(ws_cb, notif_service)(
        {
            "vehicle_id": "XEV-001",
            "event": {
                "event_id": "e1",
                "session_id": "s1",
                "event_type": ChargingEventType.CHARGING_STARTED.value,
                "timestamp": now.isoformat(),
            },
        }
    )
    wrap_trip_callback(ws_cb, notif_service)(
        {"trip_id": "t1", "vehicle_id": "XEV-001", "ended_at": now}
    )
    cmd_wrapper = wrap_command_callback(ws_cb, notif_service, cmd_repo)
    cmd_wrapper(
        {
            "command_id": "c1",
            "vehicle_id": "XEV-001",
            "operation": "lock",
            "status": CommandStatus.FAILED.value,
            "completed_at": now,
        }
    )
    cmd_wrapper(
        {
            "command_id": "c2",
            "vehicle_id": "XEV-001",
            "operation": "lock",
            "status": CommandStatus.TIMED_OUT.value,
            "completed_at": now,
        }
    )

    assert notif_service.notify_vehicle_event.call_count == 2
    assert notif_service.notify_user_event.call_count == 2
