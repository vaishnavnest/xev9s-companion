from datetime import UTC, datetime, timedelta
from threading import Event, Thread
from unittest.mock import MagicMock

import pytest
from backend.app.schemas.notification import NotificationEventType
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.telemetry_notification_evaluator import (
    TelemetryNotificationEvaluator,
)

BASE_TS = datetime(2026, 11, 30, 10, 0, tzinfo=UTC)


def _prev(battery: float, is_locked: bool, offset_seconds: int) -> dict:
    ts = BASE_TS + timedelta(seconds=offset_seconds)
    return {"battery_percentage": battery, "is_locked": is_locked, "timestamp": ts}


_BASE_PAYLOAD = {
    "vehicle_id": "XEV-001", "estimated_range_km": 250.0, "speed_kph": 0.0,
    "odometer_km": 1000.0, "latitude": 12.97, "longitude": 77.59,
    "operating_state": "parked", "charging_status": "disconnected",
    "charging_power_kw": 0.0, "cabin_preconditioning_active": False,
}


def _payload(battery: float = 80.0, is_locked: bool = True, offset_seconds: int = 0):
    ts = BASE_TS + timedelta(seconds=offset_seconds)
    return TelemetryPayload(**_BASE_PAYLOAD, timestamp=ts, battery_percentage=battery, is_locked=is_locked)


def test_low_battery_crossing_and_rearm_hysteresis():
    service = MagicMock()
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    ev.evaluate(_prev(22.0, True, 0), _payload(20.0, offset_seconds=1))
    assert service.notify_vehicle_event.call_count == 1
    kwargs = service.notify_vehicle_event.call_args.kwargs
    assert kwargs["event_type"] == NotificationEventType.BATTERY_LOW
    ev.evaluate(_prev(20.0, True, 1), _payload(15.0, offset_seconds=2))
    ev.evaluate(_prev(15.0, True, 2), _payload(22.0, offset_seconds=3))
    assert service.notify_vehicle_event.call_count == 1
    ev.evaluate(_prev(22.0, True, 3), _payload(26.0, offset_seconds=4))
    ev.evaluate(_prev(26.0, True, 4), _payload(19.0, offset_seconds=5))
    assert service.notify_vehicle_event.call_count == 2


def test_low_battery_retries_after_notification_failure():
    service = MagicMock()
    service.notify_vehicle_event.side_effect = [RuntimeError("db down"), []]
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    with pytest.raises(RuntimeError):
        ev.evaluate(_prev(22.0, True, 0), _payload(20.0, offset_seconds=1))
    assert "XEV-001" not in ev._low_battery_in_progress
    ev.evaluate(_prev(22.0, True, 1), _payload(19.0, offset_seconds=2))
    assert service.notify_vehicle_event.call_count == 2


def test_stale_or_equal_timestamps_do_not_trigger_notifications():
    service = MagicMock()
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    ev.evaluate(_prev(80.0, True, 10), _payload(15.0, False, offset_seconds=5))
    ev.evaluate(_prev(80.0, True, 10), _payload(15.0, False, offset_seconds=10))
    service.notify_vehicle_event.assert_not_called()


def test_vehicle_unlock_transition_only():
    service = MagicMock()
    ev = TelemetryNotificationEvaluator(service)
    ev.evaluate(None, _payload(80.0, is_locked=False, offset_seconds=1))
    ev.evaluate(_prev(80.0, False, 1), _payload(80.0, False, offset_seconds=2))
    service.notify_vehicle_event.assert_not_called()
    ev.evaluate(_prev(80.0, True, 2), _payload(80.0, False, offset_seconds=3))
    service.notify_vehicle_event.assert_called_once()
    kwargs = service.notify_vehicle_event.call_args.kwargs
    assert kwargs["event_type"] == NotificationEventType.VEHICLE_UNLOCKED


def _blocking_service(fail_first: bool = False, block_on: int = 1):
    entered, release, service = Event(), Event(), MagicMock()

    def dispatch(**_kwargs):
        if service.notify_vehicle_event.call_count == block_on:
            entered.set()
            assert release.wait(timeout=2)
            if fail_first:
                raise RuntimeError("transient error")
        return []

    service.notify_vehicle_event.side_effect = dispatch
    return service, entered, release


def _start_eval(ev, prev_b: float, curr_b: float, off: int, errors=None) -> Thread:
    def run():
        try:
            ev.evaluate(_prev(prev_b, True, off - 1), _payload(curr_b, offset_seconds=off))
        except RuntimeError as exc:
            if errors is None:
                raise
            errors.append(exc)

    t = Thread(target=run)
    t.start()
    return t


def test_concurrent_low_battery_evaluations_skip_duplicate():
    service, entered, release = _blocking_service()
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    t1 = _start_eval(ev, 22.0, 20.0, 1)
    assert entered.wait(timeout=2)
    _start_eval(ev, 22.0, 19.0, 2).join(timeout=2)
    release.set()
    t1.join(timeout=2)
    assert service.notify_vehicle_event.call_count == 1
    assert "XEV-001" in ev._low_battery_disarmed
    assert "XEV-001" not in ev._low_battery_in_progress


def test_concurrent_rearm_while_in_progress_keeps_vehicle_armed():
    service, entered, release = _blocking_service()
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    t1 = _start_eval(ev, 22.0, 20.0, 1)
    assert entered.wait(timeout=2)
    ev.evaluate(_prev(20.0, True, 1), _payload(26.0, offset_seconds=2))
    release.set()
    t1.join(timeout=2)
    assert "XEV-001" not in ev._low_battery_in_progress
    assert "XEV-001" not in ev._low_battery_disarmed
    ev.evaluate(_prev(26.0, True, 2), _payload(19.0, offset_seconds=3))
    assert service.notify_vehicle_event.call_count == 2


def _run_pending_case(fail_first: bool) -> tuple[MagicMock, list[Exception]]:
    service, entered, release = _blocking_service(fail_first=fail_first)
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    errors: list[Exception] = []
    t1 = _start_eval(ev, 26.0, 19.0, 1, errors=errors)
    assert entered.wait(timeout=2)
    ev.evaluate(_prev(19.0, True, 1), _payload(26.0, offset_seconds=2))
    ev.evaluate(_prev(26.0, True, 2), _payload(18.0, offset_seconds=3))
    assert "XEV-001" in ev._pending_low_battery
    release.set()
    t1.join(timeout=2)
    assert service.notify_vehicle_event.call_count == 2
    assert "XEV-001" in ev._low_battery_disarmed
    assert "XEV-001" not in ev._low_battery_in_progress
    assert "XEV-001" not in ev._pending_low_battery
    return service, errors


def test_rearm_and_second_crossing_while_in_progress_notifies_both():
    service, errors = _run_pending_case(fail_first=False)
    assert not errors
    calls = service.notify_vehicle_event.call_args_list
    assert [c.kwargs["metadata"]["battery_percentage"] for c in calls] == [19.0, 18.0]


def test_pending_crossing_is_not_lost_when_first_notification_fails():
    service, errors = _run_pending_case(fail_first=True)
    assert len(errors) == 1
    second_meta = service.notify_vehicle_event.call_args_list[1].kwargs["metadata"]
    assert second_meta == {"battery_percentage": 18.0}


def test_finally_does_not_clear_newer_reservation():
    service, t2_entered, t2_release = _blocking_service(block_on=2)
    loop_popped, allow_finally, hooked = Event(), Event(), False
    ev = TelemetryNotificationEvaluator(service, 20.0, 25.0)
    real_lock = ev._lock

    class _LockSpy:
        def __enter__(self):
            real_lock.acquire()

        def __exit__(self, *_args):
            nonlocal hooked
            real_lock.release()
            if not hooked and "XEV-001" not in ev._low_battery_in_progress:
                hooked = True
                loop_popped.set()
                assert allow_finally.wait(timeout=2)

    ev._lock = _LockSpy()  # type: ignore[assignment]
    t1 = _start_eval(ev, 26.0, 19.0, 1)
    assert loop_popped.wait(timeout=2)
    ev.evaluate(_prev(19.0, True, 1), _payload(26.0, offset_seconds=2))
    t2 = _start_eval(ev, 26.0, 18.0, 3)
    assert t2_entered.wait(timeout=2)
    allow_finally.set()
    t1.join(timeout=2)
    assert "XEV-001" in ev._low_battery_in_progress
    _start_eval(ev, 26.0, 17.0, 4).join(timeout=2)
    t2_release.set()
    t2.join(timeout=2)
    assert service.notify_vehicle_event.call_count == 2
