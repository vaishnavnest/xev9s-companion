import argparse
import math
import os

from simulator.scenarios.factory import (
    DEFAULT_LATITUDE,
    DEFAULT_LONGITUDE,
    create_scenario_executor,
    validate_percentage,
)
from simulator.scenarios.models import RemoteOperation, ScenarioType

__all__ = [
    "DEFAULT_LATITUDE",
    "DEFAULT_LONGITUDE",
    "create_scenario_executor",
    "parse_mqtt_args",
]


def _parse_lock_state(value: str) -> bool:
    """Parse initial lock state CLI values."""
    normalized = value.strip().lower()
    if normalized in ("locked", "true"):
        return True
    if normalized in ("unlocked", "false"):
        return False
    raise argparse.ArgumentTypeError(
        "initial-lock-state must be locked, unlocked, true, or false"
    )


def parse_mqtt_args(argv: list[str] | None = None) -> argparse.Namespace:
    """Parse and validate CLI arguments for the MQTT simulator."""
    env_vehicle_id = os.getenv("VEHICLE_ID", "XEV-001")
    env_interval = os.getenv("TELEMETRY_INTERVAL", "5.0")

    parser = argparse.ArgumentParser(
        description="Run the XEV 9S MQTT vehicle simulator"
    )
    parser.add_argument(
        "--vehicle-id",
        default=env_vehicle_id,
        help="Vehicle identifier",
    )
    parser.add_argument(
        "--telemetry-interval",
        default=env_interval,
        help="Telemetry publishing interval in seconds",
    )
    parser.add_argument(
        "--scenario",
        type=lambda value: value.strip().upper(),
        choices=[scenario.value for scenario in ScenarioType],
        default=None,
        help="Optional demonstration scenario to execute",
    )
    parser.add_argument(
        "--lat", type=float, default=DEFAULT_LATITUDE, help="Initial vehicle latitude"
    )
    parser.add_argument(
        "--lon", type=float, default=DEFAULT_LONGITUDE, help="Initial vehicle longitude"
    )
    parser.add_argument(
        "--offline-duration",
        type=int,
        default=35,
        help="Offline duration in seconds for CONNECTIVITY_LOSS_RESTORE",
    )
    parser.add_argument(
        "--initial-battery",
        type=float,
        default=None,
        help="Initial battery percentage (0-100)",
    )
    parser.add_argument(
        "--charging-target",
        type=float,
        default=None,
        help="Charging target percentage (0-100)",
    )
    parser.add_argument(
        "--battery-threshold",
        type=float,
        default=None,
        help="Low-battery alert threshold percentage (0-100)",
    )
    parser.add_argument(
        "--operation",
        type=lambda value: value.strip().upper(),
        choices=[op.value for op in RemoteOperation],
        default=None,
        help="Remote operation for remote-operation scenarios",
    )
    parser.add_argument(
        "--initial-lock-state",
        type=_parse_lock_state,
        default=None,
        help="Initial lock state (locked/unlocked/true/false)",
    )
    parser.add_argument(
        "--loop-route",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="Whether driving scenarios should loop the route",
    )

    args = parser.parse_args(argv)

    if args.offline_duration <= 0:
        parser.error("Offline duration must be a positive integer")

    if not args.vehicle_id.strip() or any(ch in args.vehicle_id for ch in "/+#"):
        parser.error("Vehicle ID is invalid for MQTT topics")

    try:
        args.telemetry_interval = float(args.telemetry_interval)
    except (TypeError, ValueError):
        parser.error("Telemetry interval must be a positive finite number")

    if not math.isfinite(args.telemetry_interval) or args.telemetry_interval <= 0:
        parser.error("Telemetry interval must be a positive finite number")
    if not math.isfinite(args.lat) or not -90 <= args.lat <= 90:
        parser.error("Latitude must be between -90 and 90")
    if not math.isfinite(args.lon) or not -180 <= args.lon <= 180:
        parser.error("Longitude must be between -180 and 180")

    for attr, name in (
        ("initial_battery", "--initial-battery"),
        ("charging_target", "--charging-target"),
        ("battery_threshold", "--battery-threshold"),
    ):
        value = getattr(args, attr)
        if value is not None:
            try:
                setattr(args, attr, validate_percentage(value, name))
            except ValueError as exc:
                parser.error(str(exc))

    return args


def build_run_kwargs(
    args: argparse.Namespace,
    scenario: ScenarioType | None,
) -> dict[str, object]:
    """Build keyword arguments for run_mqtt_simulator from parsed CLI args."""
    kwargs: dict[str, object] = {"latitude": args.lat, "longitude": args.lon}
    if scenario == ScenarioType.CONNECTIVITY_LOSS_RESTORE:
        kwargs["offline_duration_seconds"] = args.offline_duration
    optional_map = (
        ("initial_battery", "initial_battery_percentage"),
        ("charging_target", "charging_target_percentage"),
        ("battery_threshold", "battery_alert_threshold"),
        ("initial_lock_state", "initial_lock_state"),
        ("loop_route", "loop_route"),
    )
    for src, dest in optional_map:
        val = getattr(args, src, None)
        if val is not None:
            kwargs[dest] = val
    if getattr(args, "operation", None) is not None:
        kwargs["remote_operation"] = RemoteOperation(args.operation)
    return kwargs
