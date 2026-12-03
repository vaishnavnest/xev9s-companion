# Frontend–Backend Integration Audit Report

**Project:** XEV 9S Companion Platform  
**Audit Date:** 2026-12-03  
**Auditor Role:** Senior Full-Stack Engineer & API Integration Auditor  
**Scope:** End-to-end read-only integration audit of Flutter frontend (`frontend/xev9s_app`) and FastAPI backend (`backend/app`), including deployment/reverse-proxy configuration (`docker-compose.yml`, `nginx.conf`).

---

## 1. Executive Summary

This audit evaluated every REST API, WebSocket, authentication, and deployment integration between the XEV 9S Companion Flutter frontend and FastAPI backend.

Overall, **core vehicle telemetry, authentication (login/register/refresh/logout), vehicle listing/association, live location, trip history/details, analytics summary, and async report generation/download** are well-aligned—largely because the frontend repositories and domain models were engineered with tolerant dual-format parsers (accepting both camelCase and snake_case) and fallback logic.

However, **21 integration issues** were identified, including **3 Critical** and **7 High** severity defects that break user-facing features or degrade reliability:

| Severity | Count | Key Highlights |
| :--- | :---: | :--- |
| **Critical** | 3 | Missing `/users/me` & `/users/me/preferences` routers (all Profile & Preferences calls 404); WebSocket `command.updated` frame lacks `"event"`/`"type"` discriminator and is misclassified as `vehicleStatus` |
| **High** | 7 | Missing notification endpoints (`read-all`, `delete`, `DELETE /{id}`, `PATCH /{id}`, `GET /{id}`); `GET /vehicles/{id}/commands` ignores pagination/filters/sort; `POST /commands` ignores `Idempotency-Key`; `GET /notifications` ignores `sort`/`category`/`from`/`to`; `WS_BASE_URL` bypasses Nginx `/ws/` proxy |
| **Medium** | 6 | `GET /notifications/unread-count` 404s (falls back); `GET /vehicles/{id}/charging` returns `null` body; missing structured `error.code` causes 409 misclassification; no `connectivity.changed` WS event; JWT leaked in WS query string; charging overview lacks live SoC when idle |
| **Low** | 3 | Unconditional `.isoformat()` on `completed_at` in command WS callback; `CommandResponse` lacks `resulting_state`; `associateVehicle` `name` parameter unused |
| **Informational** | 2 | Unused backend history endpoints (`/telemetry/history`, `/history`); unimplemented vehicle nickname/removal features on both sides |
| **Total** | **21** | |

---

## 2. Audit Scope and Methodology

- **Methodology:** Independent static source-code analysis of all frontend API clients, interceptors, repositories, domain models, JSON parsers, WebSocket services, and state providers; followed by independent analysis of all backend FastAPI routers, Pydantic schemas, dependency/auth middleware, service-layer logic, WebSocket managers, MQTT handlers, and container/proxy configurations; concluded by line-by-line cross-referencing.
- **Constraints:** Strict read-only audit. No source files, schemas, configurations, or database states were modified. No secrets or `.env` credentials are exposed.
- **Confidence Levels Used:**
  - **Confirmed:** Directly verified in both frontend and backend source code.
  - **Likely:** Strong static evidence; runtime behavior depends on deployment environment.
  - **Potential:** Edge-case or future maintainability risk observed in source code.

---

## 3. Read-Only Verification Statement

No existing source files, configurations, tests, or database schemas were created, modified, renamed, or deleted during this audit. Only `FRONTEND_BACKEND_INTEGRATION_AUDIT_REPORT.md` was generated as the requested deliverable.

---

## 4. Project Architecture Overview

- **Frontend (`frontend/xev9s_app`):** Flutter application using Riverpod (`flutter_riverpod`), Dio HTTP client (`dio`), `web_socket_channel`, and `flutter_secure_storage` / `shared_preferences`. Served in Docker via unprivileged Nginx (`nginx.conf` on port `8080`) with reverse proxy rules for `/api/` and `/ws/`.
- **Backend (`backend/app`):** Python FastAPI application (`main.py`) backed by MongoDB (`pymongo` with replica set `rs0` for transactions), Eclipse Mosquitto MQTT broker (port `1884`) for vehicle simulator telemetry/commands/charging, and LocalStack (SQS + S3) for asynchronous report generation via `report-worker`.

---

## 5. Frontend API Architecture

- **Configuration (`frontend/xev9s_app/lib/core/config/app_config.dart`):**
  - `apiBaseUrl`: `--dart-define=API_BASE_URL` (default `http://localhost:8000`; Docker build sets `/api`).
  - `wsBaseUrl`: `--dart-define=WS_BASE_URL` (default `ws://localhost:8000`; Docker build sets `ws://localhost:8000`).
  - `realtimeMode`: `ws` (default) or `polling` (`pollIntervalSeconds = 10`).
- **HTTP Client (`frontend/xev9s_app/lib/core/network/api_client.dart`):**
  - `Dio` with `connectTimeout: 15s`, `receiveTimeout: 15s`, JSON `Content-Type`/`Accept` headers.
  - Unwraps `{ success, data, meta, error }` envelopes OR raw JSON `Map`/`List` via `unwrapApiEnvelope()` (`api_response_parser.dart:34-63`). Note: `null` response bodies throw `AppError.malformedResponse`.
- **Auth Interceptor (`auth_interceptor.dart`, `token_refresh_helper.dart`):**
  - `QueuedInterceptor` attaches `Authorization: Bearer <token>` on all paths except `/auth/login`, `/auth/register`, `/auth/refresh`.
  - Synchronizes concurrent `401` responses into a single `POST /auth/refresh` call using a standalone `Dio` instance and retries once (`extra['isRetry'] = true`).
- **Error Mapping (`api_error_mapper.dart`, `error_codes.dart`):**
  - Supports structured `{ "error": { "code", "message", "details" } }` and FastAPI `{"detail": "..."}` / Pydantic `[{"loc", "msg"}]` validation errors.

---

## 6. Backend API Architecture

- **Entrypoint (`backend/app/main.py`):**
  - Registers 12 routers at root (no `/api` prefix): `auth`, `vehicles`, `commands`, `telemetry`, `charging`, `location`, `trips`, `analytics`, `notifications`, `history`, `reports`, `websocket`.
  - Health endpoints: `GET /`, `GET /health`, `GET /health/database`.
- **CORS & Security (`backend/app/core/security_headers.py`):**
  - `CORSMiddleware` with `CORS_ORIGINS` defaulting to `http://localhost:8080,http://127.0.0.1:8080`, `allow_credentials=True`, `allow_methods=["*"]`, `allow_headers=["*"]`, `expose_headers=["Content-Disposition"]`.
  - Adds `X-Content-Type-Options: nosniff`, `Cache-Control: no-store`, `Cross-Origin-Resource-Policy: same-origin`.
- **Authentication (`backend/app/core/dependencies.py`, `security.py`):**
  - `HTTPBearer(auto_error=False)` validates HS256 JWT access tokens (`sub`, `iat`, `exp`, `type="access"`), default 15-minute expiry.
  - Refresh tokens are opaque 48-byte URL-safe strings, SHA-256 hashed in MongoDB `sessions` with rotation & reuse detection (`auth_service.py:63-112`).

---

## 7. Complete API Endpoint Inventory

### Backend Endpoints Implemented

| Method | Path | Router | Auth | Response Model |
| :--- | :--- | :--- | :---: | :--- |
| `POST` | `/auth/register` | `auth.py:28` | No | `UserResponse` (201) |
| `POST` | `/auth/login` | `auth.py:49` | No | `TokenResponse` (200) |
| `POST` | `/auth/refresh` | `auth.py:66` | No | `TokenResponse` (200) |
| `POST` | `/auth/logout` | `auth.py:82` | No | `{"message": ...}` (200) |
| `GET` | `/auth/me` | `auth.py:97` | Yes | `UserResponse` (200) |
| `GET` | `/vehicles` | `vehicles.py:31` | Yes | `VehicleListResponse` (200) |
| `POST` | `/vehicles/associate` | `vehicles.py:45` | Yes | `VehicleListResponse` (201) |
| `GET` | `/vehicles/{vehicle_id}/telemetry/latest` | `telemetry.py:22` | Yes | `TelemetryResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/telemetry/history` | `telemetry.py:54` | Yes | `TelemetryHistoryResponse` (200) |
| `POST` | `/vehicles/{vehicle_id}/commands` | `commands.py:45` | Yes | `CommandResponse` (202) |
| `GET` | `/vehicles/{vehicle_id}/commands` | `commands.py:76` | Yes | `list[CommandResponse]` (200) |
| `GET` | `/vehicles/{vehicle_id}/commands/{command_id}` | `commands.py:102` | Yes | `CommandResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/charging` | `charging.py:42` | Yes | `ChargingPreferencesResponse \| None` (200) |
| `PUT` | `/vehicles/{vehicle_id}/charging/preferences` | `charging.py:58` | Yes | `ChargingPreferencesResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/charging/sessions` | `charging.py:87` | Yes | `ChargingSessionHistoryResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/charging/sessions/{session_id}` | `charging.py:149` | Yes | `ChargingSessionResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/location` | `location.py:40` | Yes | `VehicleLocationResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/trips` | `trips.py:62` | Yes | `TripListResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/trips/{trip_id}` | `trips.py:96` | Yes | `TripDetail` (200) |
| `GET` | `/vehicles/{vehicleId}/analytics/summary` | `analytics.py:64` | Yes | `AnalyticsResponse` (200) |
| `GET` | `/notifications` | `notifications.py:60` | Yes | `NotificationListResponse` (200) |
| `PATCH` | `/notifications/{notification_id}/read` | `notifications.py:83` | Yes | `NotificationResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/history` | `history.py:78` | Yes | `HistoryListResponse` (200) |
| `GET` | `/vehicles/{vehicle_id}/history/{record_id}` | `history.py:111` | Yes | `HistoryDetailResponse` (200) |
| `POST` | `/reports` | `reports.py:70` | Yes | `Report` (202) |
| `GET` | `/reports` | `reports.py:89` | Yes | `ReportListResponse` (200) |
| `GET` | `/reports/{report_id}` | `reports.py:114` | Yes | `Report` (200) |
| `GET` | `/reports/{report_id}/download` | `reports.py:128` | Yes | Binary `Response` (200) |
| `WS` | `/ws/vehicles/{vehicle_id}` | `websocket.py:18` | JSON frame | Streaming JSON |
| `GET` | `/`, `/health`, `/health/database` | `main.py:179-195` | No | JSON health status |

---

## 8. Frontend–Backend API Mapping Matrix

| Frontend Repository & Method | Expected Endpoint | Backend Route | Status |
| :--- | :--- | :--- | :---: |
| `ApiAuthRepository.login` | `POST /auth/login` | `auth.py:49` | OK |
| `ApiAuthRepository.register` | `POST /auth/register` | `auth.py:28` | OK (falls back to `login`) |
| `ApiAuthRepository.currentUser` | `GET /auth/me` | `auth.py:97` | OK |
| `ApiAuthRepository.logout` | `POST /auth/logout` | `auth.py:82` | OK |
| `executeTokenRefresh` | `POST /auth/refresh` | `auth.py:66` | OK |
| `ApiProfileRepository.getProfile` | `GET /users/me` | **MISSING** | **BROKEN (404)** |
| `ApiProfileRepository.updateName` | `PATCH /users/me` | **MISSING** | **BROKEN (404)** |
| `ApiPreferencesRepository.getPreferences` | `GET /users/me/preferences` | **MISSING** | **BROKEN (404)** |
| `ApiPreferencesRepository.savePreferences` | `PUT /users/me/preferences` | **MISSING** | **BROKEN (404)** |
| `ApiVehicleRepository.listVehicles` | `GET /vehicles` | `vehicles.py:31` | OK |
| `ApiVehicleRepository.associateVehicle` | `POST /vehicles/associate` | `vehicles.py:45` | Partial (`name` unused; 409 error misclassified) |
| `ApiVehicleStatusRepository.getStatus` | `GET /vehicles/{id}/telemetry/latest` | `telemetry.py:22` | OK |
| `ApiCommandRepository.submit` | `POST /vehicles/{id}/commands` | `commands.py:45` | Partial (`Idempotency-Key` ignored) |
| `ApiCommandRepository.listCommands` | `GET /vehicles/{id}/commands` | `commands.py:76` | Partial (no pagination/filter/sort) |
| `ApiCommandRepository.getCommand` | `GET /vehicles/{id}/commands/{cid}` | `commands.py:102` | OK |
| `ApiChargingRepository.getOverview` | `GET /vehicles/{id}/charging` | `charging.py:42` | Partial (`null` body hack; no idle SoC) |
| `ApiChargingRepository.setTarget/saveSchedule/deleteSchedule` | `PUT /vehicles/{id}/charging/preferences` | `charging.py:58` | OK |
| `ApiChargingRepository.listSessions` | `GET /vehicles/{id}/charging/sessions` | `charging.py:87` | OK |
| `ApiChargingRepository.getSession` | `GET /vehicles/{id}/charging/sessions/{sid}` | `charging.py:149` | OK |
| `ApiLocationRepository.getLocation` | `GET /vehicles/{id}/location` | `location.py:40` | OK |
| `ApiTripRepository.listTrips` | `GET /vehicles/{id}/trips` | `trips.py:62` | OK |
| `ApiTripRepository.getTrip` | `GET /vehicles/{id}/trips/{tid}` | `trips.py:96` | OK |
| `ApiAnalyticsRepository.getSummary` | `GET /vehicles/{id}/analytics/summary` | `analytics.py:64` | OK |
| `ApiNotificationRepository.list` | `GET /notifications` | `notifications.py:60` | Partial (ignores `sort`/`category`/`from`/`to`) |
| `ApiNotificationRepository.unreadCount` | `GET /notifications/unread-count` | **MISSING** | Fallback works (`404` -> `list`) |
| `ApiNotificationRepository.markAllRead` | `POST /notifications/read-all` | **MISSING** | **BROKEN (404)** |
| `ApiNotificationRepository.get` | `GET /notifications/{id}` | **MISSING** | **BROKEN (404)** |
| `ApiNotificationRepository.setRead` | `PATCH /notifications/{id}` | `notifications.py:83` (`/{id}/read`) | Partial (`read: false` broken) |
| `ApiNotificationRepository.delete` | `DELETE /notifications/{id}` | **MISSING** | **BROKEN (404)** |
| `ApiNotificationRepository.deleteMany` | `POST /notifications/delete` | **MISSING** | **BROKEN (404)** |
| `ApiReportRepository.requestReport` | `POST /reports` | `reports.py:70` | OK |
| `ApiReportRepository.listReports` | `GET /reports` | `reports.py:89` | OK |
| `ApiReportRepository.getReport` | `GET /reports/{id}` | `reports.py:114` | OK |
| `ApiReportRepository.download` | `GET /reports/{id}/download` | `reports.py:128` | OK |
| `WebSocketRealtimeService.connect` | `WS /ws/vehicles/{id}` | `websocket.py:18` | Partial (command WS broken; URL proxy issue) |

---

## 9. Feature-by-Feature Integration Analysis

1. **User Registration:** Frontend (`auth_repository.dart:92`) posts `full_name`, `name`, `email`, `password`, `confirm_password` to `POST /auth/register`. Backend (`auth.py:28`, `UserCreate`) validates `full_name`, `email`, `password`, `confirm_password` and returns `UserResponse` (201). Frontend detects missing tokens and calls `login()` automatically. **Status: Working.**
2. **User Login:** Frontend (`auth_repository.dart:35`) posts `email`, `identifier`, `password` to `POST /auth/login`. Backend (`auth.py:49`, `UserLogin`) validates `email` (`EmailStr`) and `password`, returning `TokenResponse`. Frontend then fetches `GET /auth/me`. **Status: Working** (note: non-email usernames fail `EmailStr` validation).
3. **Authentication & Token Refresh:** Frontend (`auth_interceptor.dart`, `token_refresh_helper.dart`) queues concurrent 401s and posts `{'refresh_token': ..., 'refreshToken': ...}` to `POST /auth/refresh`. Backend (`auth.py:66`) rotates refresh token and returns new `TokenResponse`. **Status: Working.**
4. **User Profile:** Frontend (`profile_repository.dart:21`) calls `GET /users/me` expecting `UserProfile` (`userId`/`id`, `name`/`full_name`, `email`, `createdAt`, `vehicles`). Backend has no `/users/me` route (`GET /auth/me` exists instead). **Status: Broken (404).**
5. **Profile Editing:** Frontend (`profile_repository.dart:34`) calls `PATCH /users/me` with `{'name': ...}`. Backend has no `/users/me` route. **Status: Broken (404).**
6. **Notification & Unit Preferences:** Frontend (`preferences_repository.dart:21,34`) calls `GET/PUT /users/me/preferences`. Backend has no `/users/me/preferences` route; `TelemetryNotificationEvaluator` uses static env var `LOW_BATTERY_THRESHOLD_PERCENT=20`. **Status: Broken (404).**
7. **Vehicle Registration & Pairing:** Frontend (`vehicle_repository.dart:51`) calls `POST /vehicles/associate` with `vehicle_id` and `pairing_code` (ignores `name` param). Backend (`vehicles.py:45`) associates and returns `VehicleListResponse` (201). **Status: Working** (409 error code misclassified).
8. **Vehicle Listing & Switching:** Frontend (`vehicle_repository.dart:27`) calls `GET /vehicles` and parses `vehicles` list (`VehicleSummary.fromJson` maps `active` -> `associated`). **Status: Working.**
9. **Vehicle Removal:** Not implemented in either frontend or backend. **Status: Not Implemented.**
10. **Vehicle Details & Nickname Management:** Not implemented in either frontend or backend. **Status: Not Implemented.**
11. **Dashboard:** Aggregates `GET /vehicles/{id}/telemetry/latest` (`vehicle_status_repository.dart:24`) and WebSocket updates. **Status: Working.**
12. **Live Vehicle Status:** `GET /vehicles/{id}/telemetry/latest` (`telemetry.py:22`) returns `TelemetryResponse`, parsed by `parseVehicleStatusFromJson` (`vehicle_status_parser.dart:5`). **Status: Working.**
13. **Vehicle Location & Tracking:** `GET /vehicles/{id}/location` (`location_repository.dart:23` -> `location.py:40`) returns `VehicleLocationResponse`, parsed by `VehicleLocation.fromJson`. **Status: Working.**
14. **Remote Vehicle Controls:** `POST /vehicles/{id}/commands` works for dispatch, but `Idempotency-Key` is ignored, `GET /vehicles/{id}/commands` ignores pagination/filters/sort, and WebSocket `command.updated` frames are dropped due to missing `"event"`/`"type"` key. **Status: Partially Broken.**
15. **Charging Management:** `GET /vehicles/{id}/charging` returns `null` when unconfigured (handled via `Null` catch hack); `PUT /vehicles/{id}/charging/preferences`, `GET /sessions`, and `GET /sessions/{sid}` match backend schemas. **Status: Working with workarounds.**
16. **Trip Management & Trip History:** `GET /vehicles/{id}/trips` and `GET /vehicles/{id}/trips/{tid}` match `TripListResponse` and `TripDetail` schemas. **Status: Working.**
17. **Report Generation & Download:** `POST /reports`, `GET /reports`, `GET /reports/{id}`, and `GET /reports/{id}/download` match `Report` schemas, `Content-Disposition`, and CORS `expose_headers`. **Status: Working.**
18. **WebSocket & MQTT Communication:** Telemetry, charging, trip, and notification WS events parse correctly. Command WS updates fail due to missing `"event"` field. `connectivity.changed` WS event is never emitted. **Status: Partially Broken.**
19. **Logout & Session Management:** `POST /auth/logout` revokes refresh token in MongoDB and frontend clears local `TokenStorage`. **Status: Working.**

---

## 10. Confirmed API Contract Mismatches

Detailed in Section 18 (`API-001` through `API-019`). Key mismatches include:
- Missing `/users/me` and `/users/me/preferences` routes (`API-001`, `API-002`).
- Missing `"event": "command.updated"` in `create_command_notification_callback` (`API-003`).
- Missing notification endpoints: `POST /notifications/read-all`, `DELETE /notifications/{id}`, `POST /notifications/delete`, `PATCH /notifications/{id}`, `GET /notifications/{id}`, `GET /notifications/unread-count` (`API-004`, `API-005`, `API-006`, `API-011`).
- `GET /vehicles/{id}/commands` returns `list[CommandResponse]` and ignores all query parameters (`API-007`).
- `POST /vehicles/{id}/commands` ignores `Idempotency-Key` header (`API-008`).
- `GET /notifications` ignores `sort`, `category`, `from`, `to` (`API-009`).
- `GET /vehicles/{id}/charging` returns `null` body when no preferences exist (`API-012`).

---

## 11. Connectivity and Configuration Issues

- **Docker/K8s WebSocket Proxy Bypass (`API-010`):** `docker-compose.yml:85` and `frontend/xev9s_app/Dockerfile:44` set `API_BASE_URL=/api` (which routes through Nginx `location /api/` on port 8080) but set `WS_BASE_URL=ws://localhost:8000` (which bypasses Nginx `location /ws/` on port 8080). In Kubernetes or any non-localhost deployment where backend port 8000 is not exposed directly to the user's browser, WebSocket connections will fail.
- **CORS (`backend/app/core/security_headers.py:18`):** Defaults to `http://localhost:8080,http://127.0.0.1:8080`. Must be overridden via `CORS_ORIGINS` env var for any other web origin (e.g., `flutter run -d chrome` on a random port).

---

## 12. Authentication and Authorization Analysis

- **JWT & Refresh Flow:** Backend issues 15-minute HS256 JWTs (`security.py:16,33`) and 7-day opaque refresh tokens (`auth_service.py:15,63`). Frontend `AuthInterceptor` (`auth_interceptor.dart:12-153`) cleanly synchronizes concurrent 401s and retries with the refreshed token.
- **WebSocket Auth (`API-015`):** Backend (`websocket.py:24-45`) ignores URL query params and reads `{"token": "..."}` from the first WebSocket JSON message. Frontend (`web_socket_message_parser.dart:53-54`) still appends `?token=<jwt>&vehicleId=<id>` to the WebSocket URI, exposing the JWT in server/proxy access logs.

---

## 13. WebSocket and MQTT Integration Analysis

| Event | Backend Emitter | Payload Shape | Frontend Parser (`realtime_event.dart` / `web_socket_message_parser.dart`) | Status |
| :--- | :--- | :--- | :--- | :---: |
| Vehicle Telemetry | `create_telemetry_notification_callback` (`websocket_notifications.py:42`) | Flat `TelemetryResponse` JSON (no `event` key) | Caught by `vehicle_id`/`battery_percentage` check -> `RealtimeEventType.vehicleStatus` | **OK** |
| Charging Update | `create_charging_notification_callback` (`charging_runtime.py:23`) | `{"type": "charging_update", "vehicle_id", "event", "session"}` | `type == 'charging_update'` -> `RealtimeEventType.chargingUpdated` | **OK** |
| Command Update | `create_command_notification_callback` (`websocket_notifications.py:19`) | Flat `command` dict (no `event` or `type` key!) | Caught by `vehicle_id` check -> **misclassified as `vehicleStatus`** | **BROKEN** |
| Trip Completed | `create_trip_notification_callback` (`trip_runtime.py:18`) | `{"event": "trip.completed", "vehicle_id", "timestamp", "data"}` | `event == 'trip.completed'` -> `RealtimeEventType.tripCompleted` | **OK** |
| Notification Created | `create_user_notification_callback` (`websocket_notifications.py:63`) | `{"event": "notification.created", "vehicle_id", "timestamp", "data"}` | `event == 'notification.created'` -> `RealtimeEventType.notificationCreated` | **OK** |
| Connectivity Changed | **Not emitted** (`connectivity_runtime.py`) | N/A | `RealtimeEventType.connectivityChanged` (`connectivity.changed`) | **MISSING** |

---

## 14. Request and Response Schema Comparison

- **Auth:** `UserCreate`, `UserLogin`, `RefreshTokenRequest`, `TokenResponse`, `UserResponse` align with `AuthRepository`.
- **Vehicles:** `VehicleResponse` (`vehicle_id`, `model`, `association_status: "active"`, `connectivity_status`) aligns with `VehicleSummary.fromJson`.
- **Telemetry:** `TelemetryResponse` aligns with `parseVehicleStatusFromJson`.
- **Commands:** `CommandRequest` (`operation` lowercase) aligns with `CommandType.toBackendOperation()`. `CommandResponse` lacks `resulting_state` (optional on frontend).
- **Charging:** `ChargingPreferencesUpdate` (`target_percentage`, `schedule_enabled`, `scheduled_start_time`, `scheduled_end_time`, `scheduled_days` lowercase weekdays, `timezone`, `stop_charging_at_target`) aligns with `buildChargingPreferencesPayload`.
- **Location:** `VehicleLocationResponse` aligns with `VehicleLocation.fromJson`.
- **Trips:** `TripListResponse` and `TripDetail` align with `Trip.fromJson` and `TripDetail.fromJson`.
- **Analytics:** `AnalyticsResponse` (`{success: true, data: {period, summary, trend}, meta, error}`) uses `serialize_by_alias=True` (camelCase), which `unwrapApiEnvelope` + `AnalyticsSummary.fromJson` parse cleanly.
- **Reports:** `CreateReportRequest`, `Report`, `ReportListResponse` (`from`/`to` aliases) align with `CreateReportInput` and `Report.fromJson`.

---

## 15. Error Handling and HTTP Status Code Analysis

- Backend raises `HTTPException(status_code=..., detail=...)`, producing `{"detail": "..."}` (or Pydantic 422 `{"detail": [...]}`).
- Frontend (`api_error_mapper.dart:50-84`, `error_codes.dart:43-74`) expects structured `{ "error": { "code": "...", "message": "..." } }` for exact `ApiErrorCode` mapping and falls back to HTTP status + substring matching on `detail`.
- Because `409 Conflict` falls back to `ApiErrorCode.duplicateEmail` when `detail` doesn't match `offline`/`command`/`report` (`error_codes.dart:64`), `POST /vehicles/associate` returning `409` (`VehicleAlreadyAssociatedError`) is misclassified as `duplicateEmail` (`API-013`).

---

## 16. Database and Data Persistence Observations

- `backend/app/core/indexes.py` defines proper unique and compound indexes for `users`, `sessions`, `vehicles`, `user_vehicles`, `vehicle_telemetry`, `commands`, `charging_preferences`, `charging_sessions` (including partial unique index on active/paused sessions), `charging_events`, `trips`, `notifications`, and `reports`.
- **Missing Persistence:** No `user_preferences` collection or user-level `preferences` document exists in MongoDB to store `NotificationPreferences` and `UnitPreferences` (`API-002`), nor is there a `commands.idempotency_key` unique index (`API-008`).

---

## 17. Issues Classified by Severity

| ID | Title | Severity | Confidence | Responsible |
| :--- | :--- | :---: | :---: | :--- |
| `API-001` | Missing `GET /users/me` and `PATCH /users/me` endpoints | **Critical** | Confirmed | Backend |
| `API-002` | Missing `GET/PUT /users/me/preferences` endpoints & persistence | **Critical** | Confirmed | Backend |
| `API-003` | Command WebSocket broadcast missing `"event": "command.updated"` discriminator | **Critical** | Confirmed | Backend |
| `API-004` | Missing `POST /notifications/read-all` endpoint | **High** | Confirmed | Backend |
| `API-005` | Missing `DELETE /notifications/{id}` and `POST /notifications/delete` endpoints | **High** | Confirmed | Backend |
| `API-006` | Missing `PATCH /notifications/{id}` (unread) and `GET /notifications/{id}` endpoints | **High** | Confirmed | Backend |
| `API-007` | `GET /vehicles/{id}/commands` ignores pagination, filters, and sort; returns flat list | **High** | Confirmed | Backend |
| `API-008` | `POST /vehicles/{id}/commands` ignores `Idempotency-Key` header | **High** | Confirmed | Backend |
| `API-009` | `GET /notifications` ignores `sort`, `category`, `from`, and `to` query params | **High** | Confirmed | Backend |
| `API-010` | `WS_BASE_URL` in Docker Compose/Dockerfile bypasses Nginx `/ws/` reverse proxy | **High** | Confirmed | Both (DevOps/Frontend) |
| `API-011` | Missing `GET /notifications/unread-count` endpoint (triggers 404 fallback) | **Medium** | Confirmed | Backend |
| `API-012` | `GET /vehicles/{id}/charging` returns HTTP 200 `null` when unconfigured | **Medium** | Confirmed | Backend |
| `API-013` | Missing structured `error.code` causes 409 on `/vehicles/associate` to map to `duplicateEmail` | **Medium** | Confirmed | Both |
| `API-014` | Backend never broadcasts `connectivity.changed` WebSocket event | **Medium** | Confirmed | Backend |
| `API-015` | WebSocket client sends JWT access token in URL query parameters | **Medium** | Confirmed | Frontend |
| `API-016` | `ChargingPreferencesResponse` omits live `battery_percentage` / `charging_power_kw` when idle | **Medium** | Confirmed | Backend |
| `API-017` | `create_command_notification_callback` calls `.isoformat()` on `completed_at` without null check | **Low** | Potential | Backend |
| `API-018` | `CommandResponse` omits `resulting_state` field | **Low** | Confirmed | Backend |
| `API-019` | `VehicleRepository.associateVehicle` accepts `name` parameter but never sends it | **Low** | Confirmed | Both |
| `API-020` | Backend `/telemetry/history` and `/history` endpoints unused by frontend | **Informational** | Confirmed | Frontend |
| `API-021` | Vehicle nickname editing and vehicle removal not implemented on either side | **Informational** | Confirmed | Both |

---

## 18. Detailed Issue Register with File References

### API-001: Missing `GET /users/me` and `PATCH /users/me` Endpoints
- **Severity:** Critical | **Confidence:** Confirmed | **Affected Feature:** User Profile & Profile Editing | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/profile/data/profile_repository.dart:21-45` (`GET /users/me`, `PATCH /users/me` with `{'name': ...}`) and `user_profile.dart:37-78`.
- **Backend:** `backend/app/main.py:171-176` (no `users` router registered); `backend/app/routes/auth.py:97-101` only provides `GET /auth/me`.
- **Mismatch:** Frontend calls `/users/me` for profile view and name editing; backend has no `/users` router, returning `404 Not Found`.
- **Impact:** Profile screen fails to load full profile (`createdAt`, `vehicles`) and Edit Profile cannot save name changes.
- **Recommended Action:** Add `backend/app/routes/users.py` with `GET /users/me` (returning `UserProfile` including `id`, `email`, `full_name`, `created_at`, and `vehicles`) and `PATCH /users/me` (updating `full_name` from `name` or `full_name`).

### API-002: Missing `GET/PUT /users/me/preferences` Endpoints
- **Severity:** Critical | **Confidence:** Confirmed | **Affected Feature:** Notification & Unit Preferences | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/profile/data/preferences_repository.dart:21-45` (`GET /users/me/preferences`, `PUT /users/me/preferences`), `preferences.dart:10-138`.
- **Backend:** `backend/app/main.py:171-176` (no `/users` router); `backend/app/core/notification_config.py:7-12` uses static env var `LOW_BATTERY_THRESHOLD_PERCENT=20`.
- **Mismatch:** Frontend expects persistent per-user notification alert toggles, `lowBatteryThresholdPercent`, and `units` (`distance`, `temperature`); backend returns `404 Not Found`.
- **Impact:** Preferences screen fails to load/save; custom low-battery threshold and notification type filters are never persisted or enforced.
- **Recommended Action:** Implement `GET /users/me/preferences` and `PUT /users/me/preferences` backed by a `user_preferences` MongoDB collection, and wire `TelemetryNotificationEvaluator` / `NotificationService` to respect user preferences.

### API-003: WebSocket Command Update Missing `"event"` Discriminator
- **Severity:** Critical | **Confidence:** Confirmed | **Affected Feature:** Remote Vehicle Controls (Real-time) | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/core/realtime/web_socket_message_parser.dart:96-114`, `realtime_event.dart:52-87`.
- **Backend:** `backend/app/communication/websocket_notifications.py:25-33`.
- **Mismatch:** `create_command_notification_callback` broadcasts `{**command, "requested_at": ..., "completed_at": ...}` without `"event": "command.updated"`. Frontend `parseWebSocketRealtimeEvent` checks `decoded['event'] is String || decoded['type'] == 'charging_update'` (false), then falls through to `decoded.containsKey('vehicle_id')` (true!) and misclassifies the command update as `RealtimeEventType.vehicleStatus`.
- **Impact:** Live command status transitions (`SUCCEEDED`, `FAILED`, `TIMED_OUT`) over WebSocket are silently dropped; UI remains stuck in `SUBMITTED` until manual refresh/polling.
- **Recommended Action:** Wrap command WS broadcasts in `{"event": "command.updated", "vehicle_id": command["vehicle_id"], "timestamp": ..., "data": {...}}` (or include `"event": "command.updated"`).

### API-004: Missing `POST /notifications/read-all` Endpoint
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Notifications | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/notifications/data/notification_repository.dart:105-120` (`POST /notifications/read-all` with optional `{'vehicleId': ...}`, expects `updatedCount`/`updated_count`).
- **Backend:** `backend/app/routes/notifications.py` (no `read-all` route).
- **Impact:** "Mark all as read" fails with `404 Not Found`.
- **Recommended Action:** Implement `POST /notifications/read-all` accepting optional `vehicleId`/`vehicle_id` and returning `{"updated_count": <int>}`.

### API-005: Missing `DELETE /notifications/{id}` and `POST /notifications/delete` Endpoints
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Notifications | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/notifications/data/notification_repository.dart:155-172`.
- **Backend:** `backend/app/routes/notifications.py` (no delete routes).
- **Impact:** Single and bulk notification deletion fail with `404 Not Found`.
- **Recommended Action:** Implement `DELETE /notifications/{notification_id}` and `POST /notifications/delete` (accepting `notificationIds`/`notification_ids`, returning `{"deleted_count": <int>}`).

### API-006: Missing `PATCH /notifications/{id}` (Unread) and `GET /notifications/{id}`
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Notifications | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/notifications/data/notification_repository.dart:123-152`.
- **Backend:** `backend/app/routes/notifications.py:83-97` only implements `PATCH /notifications/{notification_id}/read`.
- **Impact:** `GET /notifications/{id}` returns 404; marking a notification as unread (`read: false`) fails with 404/405.
- **Recommended Action:** Add `GET /notifications/{notification_id}` and `PATCH /notifications/{notification_id}` accepting `{"read": bool}` (or `is_read`).

### API-007: `GET /vehicles/{vehicle_id}/commands` Lacks Pagination, Filtering, and Sorting
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Remote Vehicle Controls | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/controls/data/command_repository.dart:75-114` sends `page`, `pageSize`, `sort`, `status`, `commandType`, `from`, `to` and calls `getPaged`.
- **Backend:** `backend/app/routes/commands.py:76-99` accepts no query parameters and returns `list[CommandResponse]`.
- **Impact:** Filtering, sorting, and pagination are non-functional; entire command history is returned on every request.
- **Recommended Action:** Support `page`, `pageSize`/`page_size`, `sort`, `status`, `commandType`/`command_type`, `from`, `to` and return `{ "items": [...], "pagination": {...} }`.

### API-008: `POST /vehicles/{vehicle_id}/commands` Ignores `Idempotency-Key`
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Remote Vehicle Controls | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/controls/data/command_repository.dart:43-59` sends `Idempotency-Key` header.
- **Backend:** `backend/app/routes/commands.py:50-65`, `command_service.py:88-135` do not read `Idempotency-Key`.
- **Impact:** Network retries or double-taps create duplicate commands and duplicate MQTT publishes to the vehicle.
- **Recommended Action:** Read `Idempotency-Key` header in `submit_vehicle_command`, store `(user_id, vehicle_id, idempotency_key)` with a unique index, and return the existing command on replay.

### API-009: `GET /notifications` Ignores `sort`, `category`, `from`, and `to`
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Notifications | **Responsible:** Backend
- **Frontend:** `frontend/xev9s_app/lib/features/notifications/data/notification_response_parser.dart:7-38` sends `page`, `page_size`, `sort`, `vehicle_id`, `is_read`, `category`, `from`, `to`.
- **Backend:** `backend/app/routes/notifications.py:60-68` only accepts `page`, `page_size`, `vehicle_id`, `is_read`.
- **Impact:** Category and date-range filters in the Notifications UI have no effect on backend results.
- **Recommended Action:** Add `category`, `from`, `to`, and `sort` query parameters to `GET /notifications` and apply them in `NotificationRepository.list_notifications`.

### API-010: `WS_BASE_URL` Bypasses Nginx `/ws/` Reverse Proxy in Docker
- **Severity:** High | **Confidence:** Confirmed | **Affected Feature:** Real-Time WebSocket | **Responsible:** Both (DevOps/Frontend)
- **Frontend/Config:** `docker-compose.yml:84-85`, `frontend/xev9s_app/Dockerfile:43-44` (`API_BASE_URL=/api`, `WS_BASE_URL=ws://localhost:8000`), while `frontend/xev9s_app/nginx.conf:37-50` already configures `location /ws/`.
- **Impact:** Works only when browser and backend are on the same `localhost`; fails in Kubernetes, cloud, or LAN deployments where port 8000 is not exposed.
- **Recommended Action:** Build/derive `WS_BASE_URL` to route through the same origin (`/ws` or `ws(s)://<host>:8080`) via Nginx `location /ws/`, and update `WebSocketRealtimeService` to support relative `/ws` paths on Web.

### API-011: Missing `GET /notifications/unread-count` Endpoint
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** Notifications | **Responsible:** Backend
- **Frontend:** `notification_repository.dart:71-102` calls `GET /notifications/unread-count` and falls back to `GET /notifications?is_read=false&page=1&page_size=1` on 404.
- **Backend:** `backend/app/routes/notifications.py` has no `/unread-count` route.
- **Impact:** Extra round-trip and 404 error logs on every badge refresh.
- **Recommended Action:** Add `GET /notifications/unread-count` returning `{"unread_count": <int>}`.

### API-012: `GET /vehicles/{id}/charging` Returns HTTP 200 `null`
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** Charging Management | **Responsible:** Backend
- **Frontend:** `charging_repository.dart:53-68`, `api_response_parser.dart:36-40` (throws `AppError.malformedResponse` on `Null`, caught by string check `e.message.contains('Null')`).
- **Backend:** `backend/app/routes/charging.py:42-55` (`response_model=ChargingPreferencesResponse | None`).
- **Impact:** Fragile string-matching workaround in frontend; non-standard JSON response.
- **Recommended Action:** Return a default `ChargingPreferencesResponse` object (e.g. `target_percentage: 80`, `schedule_enabled: false`, `timezone: "UTC"`, `stop_charging_at_target: true`, `active_session: active_session`) instead of `null`.

### API-013: Missing Structured Error Codes Misclassifies `409 Conflict`
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** Error Handling / Vehicle Pairing | **Responsible:** Both
- **Frontend:** `error_codes.dart:43-74` maps `409` to `duplicateEmail` unless message contains `offline`/`telemetry`/`command`/`report`.
- **Backend:** `backend/app/routes/vehicles.py:70-74` raises `HTTPException(409, detail=...)` without an `error.code`.
- **Impact:** `VehicleAlreadyAssociatedError` (409) is misclassified as `ApiErrorCode.duplicateEmail`.
- **Recommended Action:** Return structured error payloads `{"success": false, "error": {"code": "VEHICLE_ALREADY_ASSOCIATED", "message": "..."}}` (or add `already associated` check in `error_codes.dart` as interim).

### API-014: Missing `connectivity.changed` WebSocket Event
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** Live Connectivity | **Responsible:** Backend
- **Frontend:** `realtime_event.dart:16` (`RealtimeEventType.connectivityChanged`).
- **Backend:** `connectivity_runtime.py:18-56` only dispatches `notification_service.notify_connectivity_lost/restored`.
- **Impact:** Vehicle connectivity indicator only updates via REST polling or telemetry, not instant `connectivity.changed` WS push.
- **Recommended Action:** Broadcast `{"event": "connectivity.changed", "vehicle_id": ..., "timestamp": ..., "data": {"status": "online"|"offline", "lastCommunicationAt": ...}}` when transitions occur.

### API-015: JWT Access Token Passed in WebSocket Query String
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** WebSocket Security | **Responsible:** Frontend
- **Frontend:** `web_socket_message_parser.dart:45-55` appends `?token=$token&vehicleId=$vehicleId`.
- **Backend:** `websocket.py:28-46` ignores query params and authenticates via the first JSON message `{"token": "..."}`.
- **Impact:** Redundant JWT in URL leaks bearer credentials into Nginx/reverse-proxy access logs and browser history.
- **Recommended Action:** Remove `token` from `buildVehicleWebSocketUri` query parameters; rely solely on the post-connect JSON auth frame.

### API-016: `ChargingPreferencesResponse` Omits Live SoC / Power When Idle
- **Severity:** Medium | **Confidence:** Confirmed | **Affected Feature:** Charging Management | **Responsible:** Backend
- **Frontend:** `charging_overview.dart:52-70` looks for `battery_percentage` and `charging_power_kw` at top level or in `active_session`.
- **Backend:** `charging.py:42`, `schemas/charging.py:80-93` only returns preferences + `active_session`.
- **Impact:** Charging screen opened directly (without active session) lacks current battery percentage unless telemetry is fetched separately.
- **Recommended Action:** Optionally enrich `ChargingPreferencesResponse` with latest `battery_percentage` and `charging_power_kw` from `TelemetryRepository`.

### API-017: Unconditional `.isoformat()` on `completed_at` in Command WS Callback
- **Severity:** Low | **Confidence:** Potential | **Affected Feature:** Remote Commands WS | **Responsible:** Backend
- **Backend:** `websocket_notifications.py:29` calls `command["completed_at"].isoformat()`.
- **Impact:** If a command with `completed_at=None` is ever passed to this callback, it will raise `AttributeError`.
- **Recommended Action:** Guard with `command["completed_at"].isoformat() if command.get("completed_at") else None`.

### API-018: `CommandResponse` Omits `resulting_state`
- **Severity:** Low | **Confidence:** Confirmed | **Affected Feature:** Remote Commands | **Responsible:** Backend
- **Frontend:** `command.dart:106-109` parses optional `resultingState`/`resulting_state`.
- **Backend:** `schemas/command.py:34-43` does not include `resulting_state`.
- **Recommended Action:** Include optional `resulting_state` in `CommandResponse` if needed for UI confirmation.

### API-019: `associateVehicle` Accepts `name` Parameter But Discards It
- **Severity:** Low | **Confidence:** Confirmed | **Affected Feature:** Vehicle Pairing | **Responsible:** Both
- **Frontend:** `vehicle_repository.dart:51-62` accepts `String? name` but omits it from request body.
- **Backend:** `schemas/vehicle.py:8-15` (`VehicleAssociationRequest`, `extra="forbid"`) only accepts `vehicle_id` and `pairing_code`.
- **Recommended Action:** Remove unused `name` parameter on frontend or add optional `nickname`/`name` support to `user_vehicles` on backend.

### API-020: Unused Backend History Endpoints
- **Severity:** Informational | **Confidence:** Confirmed | **Affected Feature:** History | **Responsible:** Frontend
- **Backend:** `GET /vehicles/{vehicle_id}/telemetry/history` (`telemetry.py:54`), `GET /vehicles/{vehicle_id}/history` (`history.py:78`), `GET /vehicles/{vehicle_id}/history/{record_id}` (`history.py:111`).
- **Frontend:** No repository or UI calls these endpoints.

### API-021: Vehicle Nickname Editing & Vehicle Removal Unimplemented
- **Severity:** Informational | **Confidence:** Confirmed | **Affected Feature:** Vehicle Management | **Responsible:** Both
- Neither frontend nor backend implements `PATCH /vehicles/{id}` (nickname) or `DELETE /vehicles/{id}` (unpair).

---

## 19. Backend Engineer Action Items

1. **Create `/users` router (`API-001`, `API-002`):**
   - Implement `GET /users/me`, `PATCH /users/me` (accepting `name` or `full_name`), `GET /users/me/preferences`, and `PUT /users/me/preferences` with MongoDB persistence (`user_preferences`).
   - Wire `TelemetryNotificationEvaluator` to read per-user `lowBatteryThresholdPercent` and `enabledTypes`.
2. **Fix WebSocket command & connectivity events (`API-003`, `API-014`, `API-017`):**
   - In `websocket_notifications.py:25-33`, wrap command updates with `"event": "command.updated"`, `"vehicle_id"`, `"timestamp"`, and `"data"`. Guard `completed_at` against `None`.
   - In `connectivity_runtime.py`, emit `"event": "connectivity.changed"` on `BECAME_OFFLINE` / `RESTORED_ONLINE`.
3. **Complete `/notifications` router (`API-004`, `API-005`, `API-006`, `API-009`, `API-011`):**
   - Add `GET /notifications/unread-count`, `POST /notifications/read-all`, `GET /notifications/{id}`, `PATCH /notifications/{id}` (with `read: bool`), `DELETE /notifications/{id}`, and `POST /notifications/delete`.
   - Add `category`, `from`, `to`, and `sort` query parameters to `GET /notifications`.
4. **Upgrade `/vehicles/{id}/commands` (`API-007`, `API-008`, `API-018`):**
   - Enforce `Idempotency-Key` header in `POST /vehicles/{id}/commands`.
   - Add `page`, `pageSize`, `sort`, `status`, `commandType`, `from`, `to` to `GET /vehicles/{id}/commands` and return a paginated response `{items, pagination}`.
5. **Normalize `/vehicles/{id}/charging` & error responses (`API-012`, `API-013`, `API-016`):**
   - Return a default `ChargingPreferencesResponse` instead of `null` on `GET /vehicles/{id}/charging` (and optionally include latest SoC/power).
   - Return structured error codes (`error.code`) for domain exceptions (e.g., `VEHICLE_ALREADY_ASSOCIATED`).

---

## 20. Frontend Engineer Action Items

1. **Remove JWT from WebSocket query string (`API-015`):** Update `buildVehicleWebSocketUri` in `web_socket_message_parser.dart:45-55` to omit `token` from query parameters.
2. **Remove unused `name` parameter or wire it once backend supports it (`API-019`):** Clean up `VehicleRepository.associateVehicle`.
3. **Interim 409 error mapping (`API-013`):** Until backend returns structured `error.code`, handle `"already associated"` in `ApiErrorCode.fromHttpStatus`.

---

## 21. Joint Integration Action Items

1. **Route WebSockets through Nginx `/ws/` (`API-010`):** Update `docker-compose.yml` and `Dockerfile` so `WS_BASE_URL` uses the Nginx reverse proxy (`location /ws/`) rather than `ws://localhost:8000` directly, enabling Kubernetes and remote deployments.
2. **Align Error Envelope Contract (`API-013`):** Agree on a single error envelope (`{"success": false, "error": {"code": ..., "message": ...}}`) across all FastAPI exception handlers.

---

## 22. Features Working Correctly

- User Registration (`POST /auth/register` + auto-login fallback)
- User Login (`POST /auth/login` + `GET /auth/me`)
- Token Refresh & Logout (`POST /auth/refresh`, `POST /auth/logout`)
- Vehicle Listing (`GET /vehicles`) & Live Telemetry (`GET /vehicles/{id}/telemetry/latest`)
- Vehicle Location (`GET /vehicles/{id}/location`)
- Charging Preferences Update (`PUT /vehicles/{id}/charging/preferences`) & Charging Sessions (`GET /charging/sessions`, `GET /charging/sessions/{id}`)
- Trip History & Trip Detail (`GET /vehicles/{id}/trips`, `GET /vehicles/{id}/trips/{id}`)
- Driving & Energy Analytics (`GET /vehicles/{id}/analytics/summary`)
- Report Generation, Polling, & Binary Download (`POST/GET /reports`, `GET /reports/{id}/download`)
- WebSocket Telemetry, Charging, Trip, and Notification pushes

---

## 23. Features Partially Implemented

- **Remote Vehicle Controls:** Command submission and single-command polling work, but `Idempotency-Key` is ignored, command history lacks pagination/filtering, and WebSocket `command.updated` events are misclassified.
- **Notifications:** Listing (without category/date/sort filters), mark-single-read, and WS `notification.created` work; `unread-count` works via 404 fallback; `read-all`, `unread`, `get`, and `delete` are broken.
- **Charging Overview:** Works via frontend `Null`-catching workaround when no preferences exist.
- **Vehicle Association:** Works, but `409` conflict is misclassified as `duplicateEmail` and `name` param is unused.

---

## 24. Missing or Incomplete Integrations

- **User Profile & Edit Profile (`/users/me`):** Completely missing on backend.
- **Notification & Unit Preferences (`/users/me/preferences`):** Completely missing on backend.
- **WebSocket `connectivity.changed`:** Defined on frontend, never emitted by backend.
- **Vehicle Removal & Nickname Management:** Absent on both sides.
- **Unified History (`/vehicles/{id}/history`, `/telemetry/history`):** Implemented on backend, unused by frontend.

---

## 25. Testing and Runtime Verification Results

- **Static Verification:** All 30+ backend routes, 12+ frontend repositories, domain models, parsers, and Docker/Nginx configs were directly inspected.
- **Runtime Execution:** No live runtime or database-mutating tests were executed as part of this read-only audit. All findings are verified directly from source code (`Confirmed` / `Potential`).

---

## 26. Risks and Dependencies

- **Broken Profile & Preferences on Launch:** Any user opening Profile, Edit Profile, or Preferences will immediately hit `404` errors (`API-001`, `API-002`).
- **Silent Command UI Stalls:** Users issuing Lock/Unlock/Precondition commands over WebSocket will not see real-time completion until manual refresh (`API-003`).
- **Deployment Failure Outside Localhost:** `WS_BASE_URL=ws://localhost:8000` will fail in K8s/staging/production (`API-010`).

---

## 27. Final Assessment and Recommendations

The core vehicle telemetry, trips, analytics, charging sessions, and report pipelines are solidly integrated. Prioritizing the **3 Critical** fixes (`/users` router, `/users/me/preferences`, and adding `"event": "command.updated"` to command WebSocket broadcasts) followed by the **7 High** severity items (notification CRUD, command pagination/idempotency, and Nginx WebSocket routing) will bring the platform to full end-to-end integration parity.
