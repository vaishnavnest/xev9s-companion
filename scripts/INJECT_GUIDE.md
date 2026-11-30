# `inject.py` Command Reference & Scenarios Guide

`scripts/inject.py` pushes live state and WebSocket events to the running local mock servers:
- **REST Mock Server:** `http://127.0.0.1:4010/control` (`scripts/mock_server.py`)
- **WebSocket Mock Server:** `http://127.0.0.1:4012/control` (`scripts/mock_ws_server.py`)

### Common Flags (Apply to Any Command)

| Flag | Description |
| :--- | :--- |
| `--vehicle <id>` | Target a specific vehicle (e.g. `veh_mock_9s_01` or `veh_mock_9s_02`). Default: `veh_mock_9s_01` for notifications/commands or subscribed vehicle for telemetry. |
| `--rest-only` | Update only the REST server (`4010/control`) without broadcasting over WebSocket. |
| `--ws-only` | Broadcast only over WebSocket (`4012/control`) without mutating REST state. |

---

## 1. Vehicle Dashboard & Telemetry (`vehicle.status`)

Updates battery level, speed, vehicle operating state, lock state, climate preconditioning, and odometer, and broadcasts `vehicle.status` to the dashboard.

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Parked, normal battery | `python scripts/inject.py --battery 64 --state PARKED --lock LOCKED` | Sets battery to 64%, state to `PARKED`, speed `0`, doors `LOCKED`. |
| Low battery warning (<= 20%) | `python scripts/inject.py --battery 15 --state PARKED` | Triggers low-battery warning styling on the dashboard. |
| Driving at highway speed | `python scripts/inject.py --battery 55 --speed 95 --state DRIVING --lock LOCKED` | Sets speed to `95 km/h`, state `DRIVING`, clears any active charging state. |
| Auto-switch to `DRIVING` by speed | `python scripts/inject.py --speed 42` | Automatically sets `vehicleState: DRIVING` when `--speed > 0`. |
| Doors unlocked | `python scripts/inject.py --lock UNLOCKED` | Updates lock state to `UNLOCKED` on Dashboard and Controls. |
| Climate preconditioning active | `python scripts/inject.py --climate ACTIVE` | Sets cabin preconditioning to `ACTIVE`. |
| Climate preconditioning off | `python scripts/inject.py --climate INACTIVE` | Sets cabin preconditioning to `INACTIVE`. |
| Update odometer | `python scripts/inject.py --odometer 15240.5` | Updates odometer reading to `15240.5 km`. |
| Second vehicle telemetry | `python scripts/inject.py --vehicle veh_mock_9s_02 --battery 78 --state PARKED` | Updates telemetry specifically for `veh_mock_9s_02`. |

---

## 2. Connectivity & Stale Data (`connectivity.changed`)

Simulates vehicle online/offline transitions so `StaleBanner` and offline states can be verified.

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Vehicle goes offline | `python scripts/inject.py --offline` | Sets `isOnline: false`, broadcasts `connectivity.changed` (`OFFLINE`), shows stale banner and marks location as last-known (`isCurrent: false`). |
| Vehicle comes back online | `python scripts/inject.py --online` | Sets `isOnline: true`, broadcasts `connectivity.changed` (`ONLINE`), clears stale banner. |

---

## 3. Vehicle Location (`vehicle.location`)

Updates GPS coordinates and location description on the Location map screen.

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Update GPS coordinates | `python scripts/inject.py --event vehicle.location --lat 12.9716 --lng 77.5946 --location-desc "MG Road, Bengaluru"` | Moves the vehicle marker to `(12.9716, 77.5946)` with description `"MG Road, Bengaluru"`. |
| Null / unavailable location | `python scripts/inject.py --null-location` | Sends `latitude: null, longitude: null` to trigger the `"Location unavailable"` empty state. |

---

## 4. Charging Management (`charging.updated`)

Controls charging lifecycle, power, target percentage, and session ID.

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Plugged in, not charging | `python scripts/inject.py --event charging.updated --charging CONNECTED --power 0` | Sets charging state to `CONNECTED` at `0 kW`. |
| Actively fast charging | `python scripts/inject.py --battery 42 --state CHARGING --charging CHARGING --power 48.5 --target 80` | Sets `CHARGING` at `48.5 kW`, target `80%`, updates both `vehicle.status` and `charging.updated`. |
| Charging paused | `python scripts/inject.py --event charging.updated --charging PAUSED --power 0` | Sets charging state to `PAUSED`. |
| Charging completed | `python scripts/inject.py --battery 80 --state PARKED --charging COMPLETED --power 0` | Marks charging `COMPLETED` at `80%` and vehicle `PARKED`. |
| Unplugged | `python scripts/inject.py --event charging.updated --charging NOT_CONNECTED --power 0` | Resets charging state to `NOT_CONNECTED`. |
| Custom session ID & target | `python scripts/inject.py --event charging.updated --charging CHARGING --power 35.0 --target 90 --session-id ses_mock_02` | Broadcasts charging update tied to `ses_mock_02` with `90%` target. |

---

## 5. Remote Controls (`command.updated`)

Simulates remote command execution outcomes (`ACCEPTED`, `EXECUTING`, `SUCCEEDED`, `FAILED`, `TIMED_OUT`).

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Command accepted | `python scripts/inject.py --event command.updated --command-id cmd_7731 --command-type LOCK --command-status ACCEPTED` | Moves command `cmd_7731` to `ACCEPTED`. |
| Command executing | `python scripts/inject.py --event command.updated --command-id cmd_7731 --command-type LOCK --command-status EXECUTING` | Moves command `cmd_7731` to `EXECUTING`. |
| Command succeeded | `python scripts/inject.py --event command.updated --command-id cmd_7731 --command-type LOCK --command-status SUCCEEDED` | Completes `cmd_7731` as `SUCCEEDED` (triggers Phase 6 snackbar if outside `/controls`). |
| Command failed | `python scripts/inject.py --event command.updated --command-id cmd_7731 --command-type LOCK --command-status FAILED --failure-reason VEHICLE_DRIVING` | Fails `cmd_7731` with `VEHICLE_DRIVING` reason (also recorded in `announcedCommandIdsProvider` for notification dedup). |
| Command timed out | `python scripts/inject.py --event command.updated --command-id cmd_7732 --command-type START_PRECONDITIONING --command-status TIMED_OUT` | Marks `cmd_7732` as `TIMED_OUT`. |

---

## 6. Trips & Driving/Energy Analytics (`trip.completed`)

Emits completed trips and updates REST trip history so both `/trips` and `/analytics` (Driving & Energy) reflect new driving activity.

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Completed trip (custom metrics) | `python scripts/inject.py --event trip.completed --trip-id trp_live_01 --trip-distance 18.4 --trip-energy 3.1 --trip-duration 1500` | Appends `trp_live_01` to REST trips and broadcasts `trip.completed` so Trips & Analytics refresh. |
| Drive & Energy quick shortcut | `python scripts/inject.py --drive-energy --trip-distance 24.0 --trip-energy 4.2` | Emits a `trip.completed` event (`24.0 km`, `4.2 kWh`) for Driving & Energy verification. |

---

## 7. Notifications (`notification.created`) — By Category & Type

Every notification command updates the REST store (`4010/control`, so `GET /notifications` and `GET /notifications/unread-count` stay consistent) **and** broadcasts `notification.created` over WebSocket (`4012/control`).

### Category: `BATTERY`
| Type | Command | Deep Link Target |
| :--- | :--- | :--- |
| `LOW_BATTERY` | `python scripts/inject.py --notify-type LOW_BATTERY` | `/charging` |

### Category: `CHARGING`
| Type | Command | Deep Link Target |
| :--- | :--- | :--- |
| `CHARGING_STARTED` | `python scripts/inject.py --notify-type CHARGING_STARTED` | `/charging/sessions/ses_mock_01` |
| `CHARGING_COMPLETED` | `python scripts/inject.py --notify-type CHARGING_COMPLETED` | `/charging/sessions/ses_mock_01` |
| `CHARGING_INTERRUPTED` | `python scripts/inject.py --notify-type CHARGING_INTERRUPTED` | `/charging/sessions/ses_mock_01` |

### Category: `VEHICLE`
| Type | Command | Deep Link Target |
| :--- | :--- | :--- |
| `VEHICLE_UNLOCKED` | `python scripts/inject.py --notify-type VEHICLE_UNLOCKED` | `/controls` |
| `TRIP_COMPLETED` | `python scripts/inject.py --notify-type TRIP_COMPLETED` | `/trips/trp_0101` |

### Category: `REMOTE_OPERATION`
| Type | Command | Deep Link Target |
| :--- | :--- | :--- |
| `COMMAND_FAILED` | `python scripts/inject.py --notify-type COMMAND_FAILED` | `/controls` (`referenceId: cmd_7731`) |
| `COMMAND_TIMED_OUT` | `python scripts/inject.py --notify-type COMMAND_TIMED_OUT` | `/controls` (`referenceId: cmd_7732`) |

### Category: `CONNECTIVITY`
| Type | Command | Deep Link Target |
| :--- | :--- | :--- |
| `VEHICLE_OFFLINE` | `python scripts/inject.py --notify-type VEHICLE_OFFLINE` | `/location` |
| `CONNECTIVITY_RESTORED` | `python scripts/inject.py --notify-type CONNECTIVITY_RESTORED` | `/home` |

### Special Notification Scenarios

| Scenario | Command | What It Does |
| :--- | :--- | :--- |
| Custom title, message & deep link | `python scripts/inject.py --notify-type TRIP_COMPLETED --notify-title "Weekend drive" --notify-message "42 km completed" --notify-screen TRIPS --notify-ref trp_0102` | Injects a custom notification linking directly to `/trips/trp_0102`. |
| Notification for 2nd vehicle | `python scripts/inject.py --vehicle veh_mock_9s_02 --notify-type LOW_BATTERY` | Creates an unread notification for `veh_mock_9s_02` (tapping it switches active vehicle with a snackbar). |
| Already-read notification | `python scripts/inject.py --notify-type CHARGING_COMPLETED --notify-read` | Inserts a read notification (does **not** increment unread badge or show a banner). |
| Burst collapse (4 in < 1s) | `python scripts/inject.py --notify-burst 4` | Injects 4 unread notifications in rapid succession to trigger the collapsed `"4 new notifications"` banner. |
| Duplicate command suppression test | `python scripts/inject.py --event command.updated --command-id cmd_7731 --command-status FAILED --failure-reason VEHICLE_DRIVING` then `python scripts/inject.py --notify-type COMMAND_FAILED --notify-ref cmd_7731` | Phase 6 listener announces `cmd_7731` once; the matching `COMMAND_FAILED` notification is suppressed from showing a second banner while still appearing in `/notifications` and incrementing the unread badge. |
