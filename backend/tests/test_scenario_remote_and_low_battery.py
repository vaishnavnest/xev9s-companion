import json
from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

from backend.app.communication.mqtt_scenario_handler import MQTTScenarioHandler
from backend.app.schemas.command import CommandStatus
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.command_response_service import CommandResponseService
from backend.app.services.command_service import CommandService
from backend.app.services.telemetry_notification_evaluator import (
    TelemetryNotificationEvaluator,
)
from backend.app.services.telemetry_service import TelemetryService


def _telemetry(vehicle_id: str, ts: datetime, battery: float) -> TelemetryPayload:
    return TelemetryPayload(
        vehicle_id=vehicle_id,
        timestamp=ts,
        battery_percentage=battery,
        estimated_range_km=200.0,
        speed_kph=0.0,
        odometer_km=100.0,
        latitude=12.9716,
        longitude=77.5946,
        operating_state="parked",
        is_locked=True,
        charging_status="disconnected",
        charging_power_kw=0.0,
        cabin_preconditioning_active=False,
    )


def _build_command_stack():
    commands: dict[str, dict] = {}
    published: list[tuple[str, dict]] = []

    cmd_repo = MagicMock()
    def create_cmd(user_id, vehicle_id, request):
        doc = {
            "command_id": f"cmd-{len(commands) + 1}",
            "user_id": user_id,
            "vehicle_id": vehicle_id,
            "operation": request.operation.value,
            "status": CommandStatus.SUBMITTED,
        }
        commands[doc["command_id"]] = doc
        return dict(doc)

    def get_for_resp(command_id, vehicle_id):
        doc = commands.get(command_id)
        return dict(doc) if doc and doc["vehicle_id"] == vehicle_id else None

    def update_result(command_id, vehicle_id, status, completed_at, failure_reason=None):
        doc = commands[command_id]
        doc["status"] = status
        doc["completed_at"] = completed_at
        doc["failure_reason"] = failure_reason
        return dict(doc)

    cmd_repo.create_command.side_effect = create_cmd
    cmd_repo.get_command_for_response.side_effect = get_for_resp
    cmd_repo.update_command_result.side_effect = update_result

    veh_repo = MagicMock()
    veh_repo.associations.find_one.return_value = {"user_id": "user-1", "vehicle_id": "XEV-070"}
    veh_repo.is_vehicle_associated_with_user.return_value = True
    veh_repo.get_active_vehicle_by_id.return_value = {"vehicle_id": "XEV-070", "is_active": True}

    tel_repo = MagicMock()
    tel_repo.get_latest_telemetry.return_value = {"timestamp": datetime.now(UTC)}

    cmd_service = CommandService(cmd_repo, veh_repo, tel_repo, lambda vid, p: published.append((vid, p)))
    resp_service = CommandResponseService(cmd_repo, MagicMock())
    handler = MQTTScenarioHandler(command_service=cmd_service, vehicle_repository=veh_repo)
    return commands, published, handler, resp_service


def test_remote_op_success_and_failure_use_command_service():
    commands, published, handler, resp_service = _build_command_stack()

    # REMOTE_OP_SUCCESS
    handler.handle_message(
        "xev9s/vehicles/XEV-070/scenarios/events",
        json.dumps({"event_type": "scenario_remote_op_requested", "vehicle_id": "XEV-070", "operation": "UNLOCK"}).encode(),
    )
    assert len(published) == 1
    cmd_id_1 = published[0][1]["command_id"]
    resp_service.handle_response({
        "command_id": cmd_id_1,
        "vehicle_id": "XEV-070",
        "operation": "UNLOCK",
        "status": "SUCCESS",
        "timestamp": datetime.now(UTC).isoformat(),
    })
    assert commands[cmd_id_1]["status"] == CommandStatus.SUCCEEDED

    # REMOTE_OP_FAILURE
    handler.handle_message(
        "xev9s/vehicles/XEV-070/scenarios/events",
        json.dumps({"event_type": "scenario_remote_op_requested", "vehicle_id": "XEV-070", "operation": "LOCK"}).encode(),
    )
    assert len(published) == 2
    cmd_id_2 = published[1][1]["command_id"]
    resp_service.handle_response({
        "command_id": cmd_id_2,
        "vehicle_id": "XEV-070",
        "operation": "LOCK",
        "status": "FAILED",
        "details": {"reason": "Vehicle is already locked"},
        "timestamp": datetime.now(UTC).isoformat(),
    })
    assert commands[cmd_id_2]["status"] == CommandStatus.FAILED
    assert commands[cmd_id_2]["failure_reason"] == "Vehicle is already locked"


def test_low_battery_scenario_triggers_real_notification_and_preserves_default():
    notif_service = MagicMock()
    evaluator = TelemetryNotificationEvaluator(notif_service)
    tel_repo = MagicMock()
    latest: dict[str, dict] = {}
    tel_repo.get_latest_telemetry.side_effect = lambda vid: latest.get(vid)
    tel_repo.save_telemetry.side_effect = lambda t: latest.setdefault(t.vehicle_id, t.model_dump()) or latest.update({t.vehicle_id: t.model_dump()}) or t.model_dump()
    veh_repo = MagicMock()
    veh_repo.get_active_vehicle_by_id.return_value = {"is_active": True}

    tel_service = TelemetryService(tel_repo, veh_repo, on_telemetry_ingested=evaluator.evaluate)
    handler = MQTTScenarioHandler(telemetry_evaluator=evaluator)

    t0 = datetime.now(UTC)
    handler.handle_message(
        "xev9s/vehicles/XEV-070/scenarios/events",
        json.dumps({"event_type": "scenario_low_battery_configured", "vehicle_id": "XEV-070", "threshold": 30.0}).encode(),
    )

    # Crossing below 30% triggers notification once; 28% does not duplicate
    tel_service.ingest_telemetry(_telemetry("XEV-070", t0, 36.0))
    tel_service.ingest_telemetry(_telemetry("XEV-070", t0 + timedelta(seconds=5), 29.0))
    tel_service.ingest_telemetry(_telemetry("XEV-070", t0 + timedelta(seconds=10), 28.0))
    assert notif_service.notify_vehicle_event.call_count == 1
    assert notif_service.notify_vehicle_event.call_args.kwargs["event_type"] == NotificationEventType.BATTERY_LOW

    # Re-arm above 35% and cross again
    tel_service.ingest_telemetry(_telemetry("XEV-070", t0 + timedelta(seconds=15), 36.0))
    tel_service.ingest_telemetry(_telemetry("XEV-070", t0 + timedelta(seconds=20), 29.0))
    assert notif_service.notify_vehicle_event.call_count == 2

    # Normal vehicle without override still uses default 20% threshold
    tel_service.ingest_telemetry(_telemetry("XEV-999", t0, 36.0))
    tel_service.ingest_telemetry(_telemetry("XEV-999", t0 + timedelta(seconds=5), 29.0))
    assert notif_service.notify_vehicle_event.call_count == 2


def test_new_vehicle_first_telemetry_below_threshold_triggers_once():
    notif_service = MagicMock()
    evaluator = TelemetryNotificationEvaluator(notif_service)
    tel_repo = MagicMock()
    latest: dict[str, dict] = {}
    tel_repo.get_latest_telemetry.side_effect = lambda vid: latest.get(vid)
    tel_repo.save_telemetry.side_effect = lambda t: latest.update({t.vehicle_id: t.model_dump()}) or t.model_dump()
    veh_repo = MagicMock()
    veh_repo.get_active_vehicle_by_id.return_value = {"is_active": True}

    tel_service = TelemetryService(tel_repo, veh_repo, on_telemetry_ingested=evaluator.evaluate)
    handler = MQTTScenarioHandler(telemetry_evaluator=evaluator)
    t0 = datetime.now(UTC)

    handler.handle_message(
        "xev9s/vehicles/XEV-NEW/scenarios/events",
        json.dumps({"event_type": "scenario_low_battery_configured", "vehicle_id": "XEV-NEW", "threshold": 30.0}).encode(),
    )

    # First-ever telemetry (previous=None) already below 30% triggers BATTERY_LOW once
    tel_service.ingest_telemetry(_telemetry("XEV-NEW", t0, 29.0))
    tel_service.ingest_telemetry(_telemetry("XEV-NEW", t0 + timedelta(seconds=5), 28.0))
    assert notif_service.notify_vehicle_event.call_count == 1

    # Re-arms above 35% and triggers again on next crossing
    tel_service.ingest_telemetry(_telemetry("XEV-NEW", t0 + timedelta(seconds=10), 36.0))
    tel_service.ingest_telemetry(_telemetry("XEV-NEW", t0 + timedelta(seconds=15), 29.0))
    assert notif_service.notify_vehicle_event.call_count == 2

    # Global default (20%) on a brand-new vehicle with first telemetry at 19%
    tel_service.ingest_telemetry(_telemetry("XEV-DEF", t0, 19.0))
    assert notif_service.notify_vehicle_event.call_count == 3
