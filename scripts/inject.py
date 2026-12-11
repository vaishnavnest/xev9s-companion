"""
inject.py — Manually push real-time data to the running XEV 9S mock servers
across all currently implemented features:
  - Dashboard / Telemetry (vehicle.status)
  - Location (vehicle.location)
  - Charging (charging.updated)
  - Remote Controls (command.updated)
  - Connectivity (connectivity.changed)
  - Trips (trip.completed)
  - Driving & Energy (trip.completed + energy/odometer telemetry)
  - Notifications (notification.created)

Usage:
  python scripts/inject.py [options]

Examples:
  # Dashboard telemetry: 64% battery, parked, locked
  python scripts/inject.py --battery 64 --state PARKED --lock LOCKED

  # Vehicle driving at 95 km/h, 55% battery
  python scripts/inject.py --battery 55.0 --speed 95.0 --state DRIVING --lock LOCKED

  # Location update
  python scripts/inject.py --event vehicle.location --lat 12.9716 --lng 77.5946 --location-desc "MG Road, Bengaluru"

  # Start charging at 48.5 kW
  python scripts/inject.py --battery 42.0 --state CHARGING --charging CHARGING --power 48.5 --target 80

  # Remote command update (e.g. failed lock)
  python scripts/inject.py --event command.updated --command-id cmd_7731 --command-type LOCK --command-status FAILED --failure-reason VEHICLE_DRIVING

  # Completed trip + Driving & Energy update
  python scripts/inject.py --event trip.completed --trip-id trp_live_01 --trip-distance 18.4 --trip-energy 3.1 --trip-duration 1500

  # Inject a live notification (updates REST store + broadcasts WS event)
  python scripts/inject.py --event notification.created --notify-type LOW_BATTERY --notify-title "Low battery" --notify-message "Battery at 15%" --notify-screen CHARGING

  # Inject a burst of 4 notifications in 1 second
  python scripts/inject.py --notify-burst 4
"""

import argparse
import json
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone

REST_CONTROL = "http://127.0.0.1:4010/control"
WS_CONTROL = "http://127.0.0.1:4012/control"

RESET = "\033[0m"
GREEN = "\033[92m"
YELLOW = "\033[93m"
RED = "\033[91m"
CYAN = "\033[96m"
BOLD = "\033[1m"
DIM = "\033[2m"

NOTIFICATION_DEFAULTS = {
    "LOW_BATTERY": ("BATTERY", "Low battery alert", "Battery dropped to 18%. Consider charging soon.", "CHARGING", None),
    "CHARGING_STARTED": ("CHARGING", "Charging started", "DC fast charging started at 48.5 kW.", "CHARGING", "ses_mock_01"),
    "CHARGING_COMPLETED": ("CHARGING", "Charging completed", "Battery reached your 80% target.", "CHARGING", "ses_mock_01"),
    "CHARGING_INTERRUPTED": ("CHARGING", "Charging interrupted", "Charging stopped unexpectedly.", "CHARGING", "ses_mock_01"),
    "VEHICLE_UNLOCKED": ("VEHICLE", "Vehicle unlocked", "Doors were unlocked remotely.", "CONTROLS", None),
    "COMMAND_FAILED": ("REMOTE_OPERATION", "Remote command failed", "Lock command failed while vehicle is driving.", "CONTROLS", "cmd_7731"),
    "COMMAND_TIMED_OUT": ("REMOTE_OPERATION", "Remote command timed out", "Climate preconditioning timed out.", "CONTROLS", "cmd_7732"),
    "VEHICLE_OFFLINE": ("CONNECTIVITY", "Vehicle offline", "No telemetry received for 15 minutes.", "LOCATION", None),
    "CONNECTIVITY_RESTORED": ("CONNECTIVITY", "Connectivity restored", "Vehicle is back online.", "HOME", None),
    "TRIP_COMPLETED": ("VEHICLE", "Trip completed", "Completed a 18.4 km trip (3.1 kWh used).", "TRIPS", "trp_0101"),
}


def post(url: str, payload: dict) -> dict:
    data = json.dumps(payload).encode()
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=3) as resp:
        return json.loads(resp.read())


def print_state(label: str, s: dict):
    battery = s.get("batteryPercent", s.get("battery", "?"))
    try:
        bval = float(battery)
        bcolor = RED if bval <= 20 else YELLOW if bval <= 40 else GREEN
        bstr = f"{bcolor}{bval}%{RESET}"
    except Exception:
        bstr = str(battery)

    rows = [
        ("Battery", bstr),
        ("Speed", f"{s.get('speed', s.get('speedKmh', '?'))} km/h"),
        ("Vehicle State", s.get("vehicleState", "?")),
        ("Connectivity", "ONLINE" if s.get("isOnline", True) else "OFFLINE"),
        ("Lock State", s.get("lockState", "?")),
        ("Climate", s.get("preconditioningState", "?")),
        ("Charging", s.get("chargingState", "?")),
        ("Charging Power", f"{s.get('powerKw', 'None')} kW"),
        ("Odometer", f"{s.get('odometerKm', '?')} km"),
    ]
    print(f"  {BOLD}{label}{RESET}")
    for k, v in rows:
        print(f"    {DIM}{k:<18}{RESET} {v}")


def _build_notification(args, seq: int = 0) -> dict:
    n_type = (args.notify_type or "LOW_BATTERY").upper()
    default_cat, default_title, default_msg, default_screen, default_ref = NOTIFICATION_DEFAULTS.get(
        n_type,
        ("VEHICLE", "Vehicle alert", "New vehicle notification.", "NOTIFICATIONS", None),
    )
    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    nid = f"notif_inj_{int(time.time() * 1000)}_{seq}"
    screen = (args.notify_screen or default_screen).upper()
    ref_id = args.notify_ref if args.notify_ref is not None else default_ref
    return {
        "notificationId": nid,
        "vehicleId": (args.vehicle or "veh_mock_9s_01").strip(),
        "type": n_type,
        "category": (args.notify_category or default_cat).upper(),
        "title": args.notify_title or default_title,
        "message": args.notify_message or default_msg,
        "occurredAt": now_iso,
        "read": bool(args.notify_read),
        "link": {"screen": screen, "referenceId": ref_id},
    }


def _send_payload(payload: dict, rest_only: bool, ws_only: bool):
    if not ws_only:
        try:
            rest_payload = {k: v for k, v in payload.items() if k != "event"}
            result = post(REST_CONTROL, rest_payload)
            print(f"{GREEN}✔ REST (4010){RESET} state updated")
            state = result.get("data", result).get("state", {})
            if state:
                print_state("REST state now:", state)
        except urllib.error.URLError as e:
            print(f"{RED}✘ REST (4010){RESET} — unreachable: {e.reason} (is mock_server.py running?)")

    if not rest_only:
        try:
            result = post(WS_CONTROL, payload)
            print(f"{GREEN}✔ WS   (4012){RESET} broadcast '{payload.get('event')}' sent")
            state = result.get("state", {})
            if state:
                print_state("WS state now:", state)
        except urllib.error.URLError as e:
            print(f"{RED}✘ WS   (4012){RESET} — unreachable: {e.reason} (is mock_ws_server.py running?)")


def main():
    parser = argparse.ArgumentParser(
        description="Inject real-time data into XEV 9S mock servers for all implemented features.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    # Telemetry & Vehicle Status
    parser.add_argument("--battery", type=float, help="Battery %% (0–100)")
    parser.add_argument("--speed", type=float, help="Speed in km/h")
    parser.add_argument("--state", type=str, help="Vehicle state: PARKED | DRIVING | CHARGING | OFFLINE")
    parser.add_argument("--lock", type=str, help="Lock state: LOCKED | UNLOCKED")
    parser.add_argument("--climate", type=str, help="Preconditioning: INACTIVE | ACTIVE")
    parser.add_argument("--odometer", type=float, help="Odometer reading in km")
    parser.add_argument("--vehicle", type=str, help="Target vehicle ID (default: veh_mock_9s_01)")

    # Charging
    parser.add_argument("--charging", type=str, help="Charging state: NOT_CONNECTED | CONNECTED | CHARGING | PAUSED | COMPLETED")
    parser.add_argument("--power", type=float, help="Charging power in kW (e.g. 48.5)")
    parser.add_argument("--target", type=int, help="Charging target %% (20–100)")
    parser.add_argument("--session-id", type=str, help="Active charging session ID")

    # Location
    parser.add_argument("--lat", type=float, help="Latitude for vehicle.location")
    parser.add_argument("--lng", type=float, help="Longitude for vehicle.location")
    parser.add_argument("--location-desc", type=str, help="Human-readable location description")
    parser.add_argument("--null-location", action="store_true", help="Send null latitude/longitude for vehicle.location")

    # Remote Controls
    parser.add_argument("--command-id", type=str, help="Command ID for command.updated")
    parser.add_argument("--command-type", type=str, help="Command type (e.g. LOCK, UNLOCK, START_PRECONDITIONING)")
    parser.add_argument("--command-status", type=str, help="Command status: ACCEPTED | EXECUTING | SUCCEEDED | FAILED | TIMED_OUT")
    parser.add_argument("--failure-reason", type=str, help="Failure reason code for FAILED command")

    # Trips & Drive/Energy
    parser.add_argument("--trip-id", type=str, help="Trip ID for trip.completed")
    parser.add_argument("--trip-distance", type=float, help="Trip distance in km")
    parser.add_argument("--trip-energy", type=float, help="Trip energy consumed in kWh")
    parser.add_argument("--trip-duration", type=int, help="Trip duration in seconds")
    parser.add_argument("--drive-energy", action="store_true", help="Emit a completed trip + energy/odometer update for Trips & Driving/Energy")

    # Notifications
    parser.add_argument("--notify-type", type=str, choices=list(NOTIFICATION_DEFAULTS.keys()), help="NotificationType")
    parser.add_argument("--notify-category", type=str, help="NotificationCategory override")
    parser.add_argument("--notify-title", type=str, help="Notification title")
    parser.add_argument("--notify-message", type=str, help="Notification message")
    parser.add_argument("--notify-screen", type=str, help="Deep-link AppScreen (HOME|LOCATION|CHARGING|CONTROLS|TRIPS|DRIVING_ENERGY|NOTIFICATIONS|PROFILE)")
    parser.add_argument("--notify-ref", type=str, help="Deep-link referenceId")
    parser.add_argument("--notify-read", action="store_true", help="Mark injected notification as already read")
    parser.add_argument("--notify-burst", type=int, help="Inject N live notifications in quick succession")

    # Connectivity shortcuts
    parser.add_argument("--offline", action="store_true", help="Set vehicle offline")
    parser.add_argument("--online", action="store_true", help="Set vehicle back online")

    # Event type
    parser.add_argument(
        "--event",
        type=str,
        default="vehicle.status",
        choices=[
            "vehicle.status",
            "charging.updated",
            "connectivity.changed",
            "vehicle.location",
            "command.updated",
            "trip.completed",
            "notification.created",
        ],
        help="WS event type to broadcast (default: vehicle.status)",
    )

    # Server targeting
    parser.add_argument("--rest-only", action="store_true", help="Only update REST server (port 4010)")
    parser.add_argument("--ws-only", action="store_true", help="Only update WS server (port 4012)")

    args = parser.parse_args()

    if len(sys.argv) == 1:
        parser.print_help()
        sys.exit(0)

    # Burst notifications mode
    if args.notify_burst and args.notify_burst > 0:
        types = list(NOTIFICATION_DEFAULTS.keys())
        for i in range(args.notify_burst):
            if not args.notify_type:
                args.notify_type = types[i % len(types)]
            notif = _build_notification(args, seq=i)
            _send_payload(
                {
                    "event": "notification.created",
                    "vehicleId": notif["vehicleId"],
                    "notification": notif,
                },
                args.rest_only,
                args.ws_only,
            )
            time.sleep(0.15)
        return

    payload: dict = {}

    if args.battery is not None:
        payload["battery"] = args.battery
    if args.speed is not None:
        payload["speedKmh"] = args.speed
        if args.state is None:
            payload["vehicleState"] = "DRIVING" if args.speed > 0 else "PARKED"
    if args.state is not None:
        payload["vehicleState"] = args.state.upper()
    if payload.get("vehicleState") == "DRIVING" and args.charging is None:
        payload["chargingState"] = "NOT_CONNECTED"
        if args.power is None:
            payload["powerKw"] = None
    if args.charging is not None:
        payload["chargingState"] = args.charging.upper()
    if args.power is not None:
        payload["powerKw"] = args.power
    if args.target is not None:
        payload["targetPercent"] = args.target
    if args.session_id is not None:
        payload["currentSessionId"] = args.session_id
    if args.lock is not None:
        payload["lockState"] = args.lock.upper()
    if args.climate is not None:
        payload["preconditioningState"] = args.climate.upper()
    if args.odometer is not None:
        payload["odometerKm"] = args.odometer
    if args.vehicle is not None:
        payload["vehicleId"] = args.vehicle.strip()

    if args.lat is not None:
        payload["latitude"] = args.lat
    if args.lng is not None:
        payload["longitude"] = args.lng
    if args.location_desc is not None:
        payload["description"] = args.location_desc
    if args.null_location:
        payload["nullLocation"] = True
        args.event = "vehicle.location"

    if args.offline:
        payload["isOnline"] = False
        if args.event == "vehicle.status":
            args.event = "connectivity.changed"
    if args.online:
        payload["isOnline"] = True
        if args.event == "vehicle.status":
            args.event = "connectivity.changed"

    if args.event == "command.updated" or args.command_status is not None:
        args.event = "command.updated"
        now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        status_val = (args.command_status or "SUCCEEDED").upper()
        payload["commandUpdate"] = {
            "commandId": args.command_id or f"cmd_inj_{int(time.time())}",
            "vehicleId": (args.vehicle or "veh_mock_9s_01").strip(),
            "commandType": (args.command_type or "LOCK").upper(),
            "status": status_val,
            "requestedAt": now_iso,
            "completedAt": now_iso if status_val in ("SUCCEEDED", "FAILED", "TIMED_OUT") else None,
            "failureReason": args.failure_reason,
        }

    if args.event == "trip.completed" or args.drive_energy:
        args.event = "trip.completed"
        now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        dist = args.trip_distance if args.trip_distance is not None else 18.4
        energy = args.trip_energy if args.trip_energy is not None else round(dist * 0.17, 1)
        dur = args.trip_duration if args.trip_duration is not None else 1500
        trip_id = args.trip_id or f"trp_inj_{int(time.time())}"
        payload["trip"] = {
            "trip_id": trip_id,
            "status": "completed",
            "started_at": now_iso,
            "ended_at": now_iso,
            "distance_km": dist,
            "duration_seconds": dur,
            "energy_consumed_kwh": energy,
            "average_speed_kmh": round((dist / max(1, dur)) * 3600, 1),
        }

    if args.event == "notification.created" or args.notify_type is not None:
        args.event = "notification.created"
        payload["notification"] = _build_notification(args)

    payload["event"] = args.event

    print(f"\n{BOLD}{CYAN}╔══ XEV 9S Data Injector ═══════════════════════╗{RESET}")
    print(f"{CYAN}  Event  : {BOLD}{args.event}{RESET}")
    print(f"{CYAN}  Fields : {json.dumps({k: v for k, v in payload.items() if k != 'event'})}{RESET}\n")

    _send_payload(payload, args.rest_only, args.ws_only)
    print()


if __name__ == "__main__":
    main()
