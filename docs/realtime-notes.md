# Realtime Service & Architecture Notes

This document captures the design, protocol contracts, backend assumptions, and trade-offs for the real-time telemetry service in the XEV 9S Companion app (Android & Web).

---

## 1. WebSocket Endpoint & Handshake

### 1.1 Endpoint URI
- **URL Pattern**: `GET /ws/vehicles/{vehicle_id}` (with fallback support for `/ws?token={accessToken}&vehicleId={vehicleId}`)
- **Scheme**: `ws://` (local development/mock/LAN) and `wss://` (production/staging)
- **Base URL**: Injected via `--dart-define=WS_BASE_URL=...` (defaults to `ws://localhost:8000` for FastAPI backend or `ws://localhost:4011` for mock server).

### 1.2 Authentication Mechanism
- **Initial Auth Message Frame**:
  - Immediately following the WebSocket HTTP upgrade handshake, the client sends an initial JSON message frame containing the access token:
    ```json
    {
      "token": "<jwt_access_token>"
    }
    ```
  - The server verifies the JWT; if invalid or missing, it terminates the connection with WebSocket close code **`1008` (Policy Violation)** or **`4001`**.
- **Handshake Rejection & Close Codes**:
  - `1008` (Policy Violation / Authentication Failure) or `4001`: Client treats as authentication failure, terminates reconnection loops, triggers token refresh / re-login, and notifies `AuthInterceptor`.
- **Query Parameter Support**:
  - The client also passes `?token={token}&vehicleId={vehicle_id}` during connection to maintain full backward compatibility with web proxies and older mock gateways. Web servers and reverse proxies (NGINX, Cloudflare, Traefik) must sanitize or redact the `token` parameter from access logs.

---

## 2. Inbound Push Events & Schemas

### 2.1 Backend Broadcast Formats
The backend communicates vehicle telemetry across the WebSocket using flat snake_case `TelemetryResponse` JSON frames or standard envelope events:

```json
{
  "vehicle_id": "veh_9S0001",
  "timestamp": "2026-11-24T10:00:00.000Z",
  "battery_percentage": 64.0,
  "estimated_range_km": 307.2,
  "speed_kph": 0.0,
  "odometer_km": 12874.3,
  "latitude": 12.9716,
  "longitude": 77.5946,
  "is_locked": true,
  "cabin_preconditioning_active": false,
  "operating_state": "PARKED",
  "charging_status": "DISCONNECTED",
  "charging_power_kw": 0.0,
  "received_at": "2026-11-24T10:00:00.000Z"
}
```

The Flutter client's `WebSocketRealtimeService` automatically maps flat `TelemetryResponse` frames directly into `RealtimeEvent` (with `RealtimeEventType.vehicleStatus`), supports backend `charging_update` payloads (`{ "type": "charging_update", "vehicle_id": ..., "event": {...}, "session": {...} }`), and decodes structured envelope frames:
```json
{
  "event": "<event_name>",
  "vehicleId": "<vehicle_id>",
  "timestamp": "2026-11-18T05:00:00.000Z",
  "data": { ... }
}
```
*(Both `vehicleId` and `vehicle_id` are accepted by `RealtimeEvent.fromJson`.)*

### 2.2 Supported Event Catalog

| Event Name / Payload | Wire Type / Schema | Client Behavior |
|----------------------|-------------------|-----------------|
| Telemetry Stream | `TelemetryResponse` (flat snake_case) | Evaluates latest telemetry, updating battery, location, range, lock, and state. |
| `vehicle.status` | `VehicleStatus` | Replaces active telemetry state if `lastUpdatedAt` or `timestamp` is newer. |
| `vehicle.location` | `VehicleLocation` | Updates active vehicle location in `vehicleLocationProvider` if `reportedAt` or `timestamp` is newer (also fed by `vehicle.status` coordinates). |
| `charging.updated` / `charging_update` | `ChargingOverview` / `{ event, session }` | Merges active charging state, power in kW, battery percentage, target percentage, schedule, and current session ID; invalidates `chargingSessionsProvider` on session completion/change. |
| `command.updated` / `command_updated` | `Command` | Realtime progress updates for remote lock/climate commands (lifecycle: `SUBMITTED` $\to$ `ACCEPTED` $\to$ `EXECUTING` $\to$ `SUCCEEDED` / `FAILED` / `TIMED_OUT`). |
| `trip.completed` | `TripDetail` summary envelope | Emitted when an active trip finishes; triggers `TripsNotifier` and matching `TripDetailNotifier` to refresh trip data. |
| `connectivity.changed` | `ConnectivityStatus` | Updates vehicle connectivity (`ONLINE` / `OFFLINE`), toggles `isStale`, and nulls live-only fields (speed, charging power). |

### 2.3 Vehicle Location Event (`vehicle.location`)

The `vehicle.location` event transmits geospatial coordinates and status updates for the vehicle location tracking feature (UC-03):

```json
{
  "event": "vehicle.location",
  "vehicleId": "veh_9S0001",
  "timestamp": "2026-11-23T04:00:00.000Z",
  "data": {
    "vehicleId": "veh_9S0001",
    "latitude": 12.9716,
    "longitude": 77.5946,
    "description": "MG Road, Bengaluru",
    "vehicleState": "DRIVING",
    "reportedAt": "2026-11-23T04:00:00.000Z",
    "isCurrent": true
  }
}
```

#### Rules & Constraints:
- **Offline / Last-Known Rule (`isCurrent = false`):** When the vehicle is offline, `isCurrent` MUST be `false` (indicating a last-known position). The client marks existing position as not current immediately when `vehicleStatusProvider` transitions to offline, displaying the stale banner and muted marker.
- **Null Coordinates:** If the vehicle has never reported GPS coordinates, `latitude` and `longitude` are `null`. The client renders the neutral `EmptyState` ("Location unavailable") and never defaults null to `(0.0, 0.0)`.
- **Coordinate Validation:** Coordinates are only valid when `latitude` $\in [-90, 90]$ and `longitude` $\in [-180, 180]$. Out-of-range coordinates are rejected safely without crashing.
- **Ordering & Filtering:** Events for mismatched vehicles or with timestamps older than the currently held `reportedAt` are discarded.

### 2.4 Charging Update Event (`charging.updated` / `charging_update`)

The `charging.updated` event transmits real-time telemetry updates for the active charging status (UC-04):

```json
{
  "event": "charging.updated",
  "vehicleId": "veh_9S0001",
  "timestamp": "2026-11-23T04:00:00.000Z",
  "data": {
    "state": "CHARGING",
    "batteryPercent": 65.0,
    "targetPercent": 80,
    "powerKw": 11.2,
    "sessionDurationSeconds": 1420,
    "schedule": {
      "enabled": true,
      "startTime": "22:00",
      "endTime": "06:00",
      "daysOfWeek": ["MON", "TUE", "WED", "THU", "FRI"]
    },
    "currentSessionId": "chs_mock_001"
  }
}
```

#### Rules & Constraints:
- **Consistency Rule:** Dashboard (`vehicleStatusProvider`) and Charging screen (`chargingOverviewProvider`) share live telemetry (`state`, `batteryPercent`, `powerKw`) harmonized via `chargingViewProvider` using timestamp-based reconciliation (newer timestamp wins).
- **Session Transition Invalidation:** When a session completes (`COMPLETED`) or gets interrupted (`INTERRUPTED`), or `currentSessionId` changes, `chargingSessionsProvider` is automatically invalidated so session history updates without user intervention.
- **Null Handling:** Null fields are parsed gracefully without throwing exceptions and presented as "-" in the UI.
- **Battery Dynamics Simulation:**
  - When a vehicle is actively driving (`DRIVING`), battery drains continuously (-0.1% per tick).
  - When actively charging (`CHARGING`), battery percentage increments smoothly (+0.2% per tick) and `sessionDurationSeconds` increments until `targetPercent` is reached.
  - Upon reaching `targetPercent`, the server transitions state to `COMPLETED`, stops charging power (`powerKw = 0.0`), and broadcasts both `charging.updated` and `vehicle.status`.
- **Broadcast Cadence:** While charging is active, `charging.updated` broadcasts every 3 seconds (synchronized with `vehicle.status`) to provide responsive real-time feedback.
- **UI Visual Synchronization:**
  - **Dynamic Progress Bar Color Tiers:** The 10-segment capsule progress bar dynamically shifts its color palette based on battery percentage ($\le 20\%$ Red warning, $21-40\%$ Amber caution, $41-75\%$ Turquoise/Teal normal, $> 75\%$ Emerald green optimal).
  - **Organic Power Surge Animation:** Active exclusively when `isCharging: true`, displaying an organic power surge flowing across the active segments with a pulsing charging tip.
  - **State-Aware Status Chip:** The status chip label, background, border, and indicator dot adapt to match the exact charging state (`Charging`, `Charging complete`, `Plugged in - not charging`, `Paused`, `Interrupted`, `Not plugged in`).

### 2.5 Trip Completed Event (`trip.completed`)

When an active trip transitions to a terminal state (`parked`, `charging`, or `interrupted`), the backend (`trip_runtime.py`) broadcasts a `trip.completed` envelope:

```json
{
  "event": "trip.completed",
  "vehicle_id": "veh_9S0001",
  "timestamp": "2026-11-27T10:15:00.000Z",
  "data": {
    "trip_id": "trip_001",
    "status": "completed",
    "started_at": "2026-11-27T09:45:00.000Z",
    "ended_at": "2026-11-27T10:15:00.000Z",
    "distance_km": 18.4,
    "duration_seconds": 1800,
    "average_speed_kmh": 36.8,
    "energy_consumed_kwh": 3.2,
    "start_location": { "latitude": 12.9716, "longitude": 77.5946 },
    "end_location": { "latitude": 12.9352, "longitude": 77.6245 }
  }
}
```

- **Frontend Handling:**
  - `TripsNotifier` (`trips_provider.dart`) listens for `trip.completed` for the active vehicle (as well as `vehicle.status` transitions from `DRIVING` to non-driving and `onResync` signals) and refreshes the first page of trips.
  - `TripDetailNotifier` (`trip_detail_provider.dart`) refreshes the active trip detail view when a matching `trip_id` (or vehicle-level event without `trip_id`) arrives.

### 2.6 Unknown & Forward-Compatible Events
The client's JSON decoder is intentionally tolerant:
- Unknown event types map to `RealtimeEventType.unknown` without throwing an exception or disconnecting the socket.
- Malformed payloads are discarded cleanly and logged to debug output.

---

## 3. Vehicle Scoping & Filtering

- **Server-Side Filtering**: When the client connects with `?vehicleId={vehicleId}`, the backend message broker (e.g., Redis Pub/Sub, RabbitMQ, Kafka) should route only events scoped to that specific vehicle to the client socket.
- **Client-Side Defense in Depth**: Even if the backend emits events for multiple user vehicles on a single multiplexed connection, `VehicleStatusNotifier` verifies `event.vehicleId == currentSelectedVehicleId` and discards mismatched events.
- **Multi-Vehicle Support & Vehicle Switching**:
  - The default authenticated user has multiple associated vehicles:
    - `veh_mock_9s_01` ("My XEV 9S"): AWD Performance model, parked / connected.
    - `veh_mock_9s_02` ("Asha's City Cruiser"): Long Range RWD model, actively fast-charging at 48.5 kW in Koramangala.
  - When the user switches vehicles in the UI, `vehicleStatusProvider` and `realtimeServiceProvider` re-scope the connection to stream the selected vehicle's telemetry.

---

## 4. Heartbeats & Disconnect Handling

- **Ping / Pong Frames**:
  - The backend should transmit standard WebSocket `Ping` control frames every 30 seconds.
  - The client platform automatically replies with `Pong` control frames.
  - If the client detects no network activity within 45 seconds or if the underlying socket drops, the client enters exponential backoff reconnection.
- **Exponential Backoff Reconnect**:
  - Delays follow `1s, 2s, 4s, 8s, 16s, max 30s` with a 0-250ms random jitter to avoid thundering herd reconnection storms on server restarts.
  - State machine transitions: `connected` $\to$ `reconnecting` $\to$ `connected` (or `disconnected` on manual logout/vehicle unselect).
- **Synthetic Resync Signal**:
  - On every successful **reconnection**, the client emits an internal `onResync` signal.
  - Downstream providers (including `vehicleStatusProvider`) immediately initiate a fresh `GET /vehicles/{id}/telemetry/latest` REST call to catch up on any state changes that occurred during the disconnected window.

---

## 5. Architectural Rule: Single Source of Truth

To avoid race conditions and fragmented telemetry across features:
> **All screens read `vehicleStatusProvider`.**
> No screen or widget should ever call `GET /vehicles/{id}/telemetry/latest` directly or subscribe directly to the raw WebSocket stream.
> Both initial REST loads, background polling, and live push frames converge into `vehicleStatusProvider`.

---

## 6. Realtime Mode Trade-offs: WebSocket vs. Polling

The XEV 9S Companion app supports both modes via compile-time flag `--dart-define=REALTIME_MODE=ws|polling`:

| Metric / Dimension | WebSocket Mode (`ws`) | Polling Mode (`polling`) |
|--------------------|----------------------|--------------------------|
| **Latency** | Real-time (< 200 ms push delivery). | Latency bounded by poll interval (default 10s). |
| **Battery Consumption** | Low when idle (single persistent TCP socket with occasional ping/pong). | High if polling interval is short due to frequent radio wakeups (cellular radio state transitions from idle to full power). |
| **Data Usage** | Minimal: small binary framing and push-only payload when telemetry changes. | Moderate to high: repeated HTTP request/response headers transmitted on every tick even if nothing changed. |
| **Server & Gateway Load** | High memory usage for holding millions of concurrent idle connections; requires stateful gateway/load-balancer architecture. | High throughput CPU/request spikes; easily cached with HTTP `ETag` / `If-None-Match` and scales horizontally with stateless servers. |
| **Reliability on Cellular Networks** | Frequent reconnections when vehicle transitions across mobile cell towers, tunnels, and weak coverage areas. | Highly resilient to intermittent dropouts; each request is independent and idempotent. |
| **App Lifecycle Integration** | Kept active while foregrounded; disconnected on backgrounding or screen lock. | Automatically paused via `WidgetsBindingObserver` / `AppLifecycleListener` when app is backgrounded, triggering an immediate resync upon foregrounding. |

### Recommendation for Decision Log (UC-02)
- **Default to WebSocket (`ws`)** for live dashboard telemetry, instant charging status, and command completion events.
- **Fallback to Polling (`polling`)** in corporate networks that block WebSocket upgrades, or as a low-cost backend fallback during server scaling events.

---

## 7. Remote Controls (UC-05) Realtime & Protocol Questions

The following questions have been identified during implementation and verification of Remote Controls for the backend and product teams:

1. **Idempotency Key Retention Window**: What is the TTL or retention window on the server for `Idempotency-Key` deduplication on `POST /vehicles/{id}/commands`? Is it per-vehicle or global across all user commands?
2. **Command Completion vs. Vehicle Telemetry Latency**: When a command reaches `SUCCEEDED`, is the backend guaranteed to return the updated physical vehicle state on immediate `GET /vehicles/{id}/status`, or is there an internal queue delay between telemetry ingestion and status cache invalidation?
3. **Out-of-Order WebSocket Delivery Guarantee**: Does the message broker guarantee in-order delivery of `command.updated` frames per vehicle? (Client enforces monotonicity via `CommandStatusMachine`, but server-side monotonic sequencing prevents spurious safety polls).
4. **Failure Reason Localization**: Are `failureReason` strings on `Command` intended to be machine-readable error codes (e.g. `VEHICLE_MOVING`, `BATTERY_TOO_LOW`) or localized user-facing sentences? (Client currently displays raw reason codes with user-friendly fallbacks).
5. **Simultaneous Multi-Vehicle Command Concurrency**: Can an account issue simultaneous commands across two distinct vehicles (e.g. unlock Vehicle A while preconditioning Vehicle B)? (Client supports independent per-vehicle tracking sessions).
6. **Command Timeout Durations**: What are the exact server-side timeout boundaries before the vehicle telematics gateway marks an in-flight command as `TIMED_OUT`? (Client displays a soft wait warning at 60s and hard tracking cap at 10 minutes).

---

## 8. Trips & History (UC-06) Backend & Realtime Integration

Contract and realtime behavior for `GET /vehicles/{vehicle_id}/trips`, `GET /vehicles/{vehicle_id}/trips/{trip_id}`, and `trip.completed`:

1. **Ongoing Trips in List:** Active/in-progress trips appear in `GET /vehicles/{vehicle_id}/trips` with `status: "ongoing"` and `null` end fields (`ended_at`, `end_location`, `duration_seconds`, `energy_consumed_kwh`). While viewing an ongoing trip, `TripsNotifier` and `TripDetailNotifier` auto-refresh on a periodic timer only while the screen is visible.
2. **Route Ordering & GPS Samples:** Route points are appended chronologically as driving telemetry arrives (`latitude`, `longitude`, `timestamp`, `speed_kmh`) and returned in `GET /vehicles/{vehicle_id}/trips/{trip_id}` (`TripDetail`).
3. **UTC Filtering:** `from` and `to` query parameters are normalized to UTC instants and filtered against `started_at`.
4. **Units:** `distance_km` is in kilometers (`km`), `energy_consumed_kwh` is in kilowatt-hours (`kWh`), and `average_speed_kmh` is in `km/h`.
5. **Trip Detection Rules:** Managed by `TripLifecycleManager` (`backend/app/services/trip_lifecycle.py`): telemetry with `operating_state == "driving"` (`TRIP_START_STATE`) starts an active trip if none exists and appends route points; transitions to `"parked"` (`TRIP_END_STATE`), `"charging"`, or `"interrupted"` complete the active trip, compute distance/duration/average speed/energy consumed, and trigger `trip.completed`.
6. **Realtime Events for Trips:** `trip.completed` is broadcast over WebSocket by `backend/app/services/trip_runtime.py`. Frontend `TripsNotifier` refreshes on `trip.completed`, `vehicle.status` (`DRIVING` $\to$ non-driving), and `onResync`; `TripDetailNotifier` refreshes on matching `trip.completed`.

---

## 9. Driving & Energy Analytics & Reports (UC-07) Backend Confirmation Items

Please confirm the following contract and operational details for `GET /vehicles/{vehicle_id}/analytics/summary` and `/reports`:

1. **Max Custom Range & Future Dates:** Confirm `366` days as the maximum custom date range span and whether `to` dates in the future are rejected with `400 VALIDATION_ERROR`.
2. **CORS Exposure of `Content-Disposition`:** For the web client to read server-suggested download filenames, backend CORS responses must include `Access-Control-Expose-Headers: Content-Disposition`.
3. **Granularity per Period:** Confirm the exact `granularity` returned for each `period`: `day` $\to$ `hour`, `week` $\to$ `day`, `month` $\to$ `day` or `week`, and how `custom` chooses `hour` vs `day` vs `week`.
4. **Efficiency Calculation & Tiny Distances:** How is `efficiency_kwh_per_100km` computed, and at what minimum distance threshold does the backend return `null` instead of an inflated ratio?
5. **Report Retention & File Format Details:** How long are generated report files retained before `download_url` expires? What are the exact CSV columns/encoding (UTF-8 with/without BOM) and PDF layout?
6. **Concurrent Report Request Limits:** What is the maximum number of concurrent non-final report requests allowed per user/vehicle before returning `429` or `409`?
7. **Realtime Event for Report Completion:** Will a WebSocket event (e.g. `report.updated` / `report.completed`) be added later, or should the client continue polling `GET /reports/{id}`?
8. **Timezone for Date Boundaries:** Confirm whether `from`/`to` (`yyyy-MM-dd`) boundaries for analytics aggregation and report generation are evaluated in UTC or vehicle/user local timezone.

---

## 10. Notifications (UC-08) Backend Confirmation Items

Please confirm the following contract and operational details for `/notifications` and `notification.created`:

1. **Server-Side Preference Filtering:** Are notifications filtered server-side according to the user's notification preferences before persisting/pushing, or should the client expect all categories?
2. **`link.referenceId` Semantics by Type:** Confirm the exact identifier placed in `link.referenceId` for each `NotificationType` (e.g. charging `sessionId` for `CHARGING_*`, `commandId` for `COMMAND_*`, `tripId` for `TRIP_COMPLETED`, or `null` when not applicable).
3. **`unread-count` Scope When `vehicleId` Is Omitted:** Confirm that `GET /notifications/unread-count` without `vehicleId` returns the total unread count across all vehicles associated with the authenticated user.
4. **Retention & History Limits:** What is the server retention window / maximum history depth for stored notifications?
5. **Cross-Device Read-State Sync:** Will read-state changes (`PATCH /notifications/{id}` or `POST /notifications/read-all`) on one device ever be pushed to other active sessions via WebSocket (currently not; client reconciles on resync/reconnect/foreground)?
6. **Ordering & Uniqueness Guarantees:** Confirm that `notificationId` is globally unique and identical between `notification.created` WebSocket events and `GET /notifications` REST responses, and that `GET /notifications` defaults to `-occurredAt` (newest first).
7. **OS Push Notifications Roadmap:** Are there plans to add FCM / APNs / Web Push delivery in a future phase (currently out of scope for UC-08)?

---

## 11. Profile & Preferences (UC-09) Backend Confirmation Items

Please confirm the following contract and operational details for `/users/me` and `/users/me/preferences`:

1. **Default Preferences for New Users:** Confirm the default preference values returned for a newly registered user (client assumes all 10 `NotificationType`s enabled, `lowBatteryThresholdPercent: 20`, `distance: KM`, `temperature: CELSIUS`).
2. **Server-Side Notification Filtering & Threshold Usage:** Confirm whether the server filters persisted/pushed notifications by `enabledTypes` and uses the user's `lowBatteryThresholdPercent` when generating `LOW_BATTERY` alerts.
3. **Allowed Threshold Range:** Confirm the allowed `lowBatteryThresholdPercent` range (`5..50` assumed).
4. **Server-Generated Reports & Units:** Confirm whether user unit preferences affect server-generated PDF/CSV reports (assumed: no; reports remain in kilometres).
5. **Future `PATCH /users/me` Fields:** Confirm whether `PATCH /users/me` may later accept additional editable profile fields beyond `name`.
6. **Account Lifecycle Features:** Confirm whether email change, password change, account deletion, vehicle nickname editing, and vehicle removal will be added in a future phase (all removed / not implemented in UC-09).
7. **Appearance / Theme Preference Scope:** Currently `ThemeMode` (`system` default, `light`, `dark`) is persisted locally on the client (`SharedPreferences` key `xev9s_theme_mode`) via the Preferences screen. Confirm whether theme preference should remain client-local or be added to `GET/PUT /users/me/preferences` later.
