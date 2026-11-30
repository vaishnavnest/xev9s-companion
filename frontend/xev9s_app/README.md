# xev9s_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Trips (UC-06)

- **Status:** Implemented (`TripsPage` at `/trips`, `TripDetailPage` at `/trips/:tripId`, `tripsProvider`, `tripDetailProvider`, `tripRouteForMapProvider`, and `ApiTripRepository`).
- **Constants** (`lib/core/constants/app_constants.dart`):
  - `tripsPageSize = 20`
  - `routeMaxRenderPoints = 500`
  - `ongoingTripRefreshSeconds = 15`
  - `tripDatePresets = ['today', 'last_7_days', 'last_30_days']`
- **Privacy Note:** Trip GPS routes are personal location data. They are kept in memory only, never persisted or cached to disk, and coordinates/request bodies are never logged.

## Dev Mock Gateway & Driving Simulation

Because Prism (`4010`) only serves static YAML examples, a local Node dev gateway (`scripts/mock-gateway.js` on port `4012`) is provided for UC-06 Trips:
- **Fixtures:** 25 completed trips across multiple days, 1 ongoing trip (`trp_ongoing_01`), 1 trip with an empty route (`trp_empty_route`), and 1 trip with null energy and null end location (`trp_null_fields`). Supports `page`, `pageSize` / `page_size`, `status`, `from`, and `to`.
- **Proxying:** All non-trip requests are forwarded to Prism on `localhost:4010` with CORS enabled.
- **Run with:**
  ```powershell
  node scripts/mock-gateway.js
  flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:4012 --dart-define=WS_BASE_URL=ws://localhost:4011/ws
  ```
- **WS Driving Simulation (`scripts/mock-ws-server.js`):** Press `d` in the mock WS terminal to emit `vehicle.status` `DRIVING`, followed automatically by `PARKED` after 20 seconds to trigger the trips list auto-refresh.

## Driving & Energy Analytics & Reports (UC-07)

- **Status:** Implemented (`AnalyticsPage` at `/analytics`, `ReportsPage` at `/analytics/reports`, `ReportRequestSheet`, `analyticsProvider`, `reportsProvider`, `reportRequestControllerProvider`, `reportDownloadControllerProvider`, `ApiAnalyticsRepository`, `ApiReportRepository`, and `FileSaverService`).
- **Packages Added:**
  - `fl_chart` (`1.3.2`): Interactive bar chart for Energy (kWh) / Distance (km) trends with custom null-point handling (no bar drawn for `null`) and touch tooltips.
  - `file_saver` (`0.7.0`): Cross-platform file download persistence on Web and Android.
- **Constants** (`lib/core/constants/app_constants.dart`):
  - `analyticsMaxCustomRangeDays = 366`
  - `reportsPageSize = 20`
  - `reportPollIntervalSeconds = 3`
  - `reportPollMaxIntervalSeconds = 10`
  - `reportPollMaxTotalSeconds = 300`
  - `chartMaxVisiblePoints = 60` (retains the latest 60 points when a trend exceeds 60 buckets)
- **Download Behavior (Web vs Android):**
  - Authenticated binary downloads use `ApiClient.getBytes` with the `Authorization` header (never putting tokens in URLs).
  - On Web, browsers may hide `Content-Disposition` unless `Access-Control-Expose-Headers: Content-Disposition` is set by the server; when absent, the client falls back to `xev9s_<type>_<from>_<to>.<ext>`. `FileSaver` triggers a browser download.
  - On Android, `FileSaver` writes the file to the platform downloads/app-documents directory and returns the saved path when available.
- **Mock Gateway Fixtures (`scripts/mock-gateway.js` on port `4012`):**
  - `GET /vehicles/{id}/analytics/summary`: Supports `week` (7 days with 1 null day, 1 day with 2 `trip_ids`, 1 day with 1 `trip_id`), `day` (`hour` granularity), `month` (`week` granularity), `custom` (echoes `from`/`to`; returns empty period `trip_count: 0` when `from <= 2020-12-31`; returns `400 VALIDATION_ERROR` when `to < from`).
  - `POST /reports`, `GET /reports`, `GET /reports/{id}`, `GET /reports/{id}/download`: Stateful in-memory lifecycle (`requested` -> `processing` at 3s -> `completed` at 8s, or `failed` with `"No data available for the requested range"` for `energy` + `csv` starting before `2020-01-01`). Downloads return `409 REPORT_NOT_READY` until `completed`, then stream a tiny valid PDF or CSV with `Access-Control-Expose-Headers: Content-Disposition`.

## Notifications (UC-08)

- **Status:** Implemented (`NotificationsPage` at `/notifications`, `NotificationDetailPage` at `/notifications/:notificationId`, `unreadCountProvider`, `notificationsProvider`, `notificationDetailProvider`, `GlobalNotificationListener`, `ApiNotificationRepository`, and live shell badge).
- **Scope Note:** OS-level push notifications (FCM / APNs / Web Push) are **not included** (out of scope for UC-08; in-memory notifications + WebSocket/polling only).
- **Constants** (`lib/core/constants/app_constants.dart`):
  - `notificationsPageSize = 20`
  - `unreadBadgeMax = 99`
  - `liveBannerCollapseWindowSeconds = 2`
  - `unreadCountRefreshSeconds = 60` (polling mode or disconnected WebSocket only)
  - `announcedCommandIdsMax = 50`
- **Dev Tool Keys (`scripts/mock-ws-server.js`):**
  - `n`: emits one `notification.created` event cycling through all 10 `NotificationType` values (`veh_9S0001`).
  - `b`: emits a burst of 4 `notification.created` events within 1 second (tests burst collapsing).
  - `m`: emits a `COMMAND_FAILED` notification with `referenceId: 'cmd_7731'` (tests duplicate suppression with Phase 6 `f` key).
  - `r`: emits `connectivity.changed` `ONLINE` (reassigned from `n`).
- **Mock Gateway Fixtures (`scripts/mock-gateway.js` on port `4012`):**
  - Stateful in-memory store of 45 notifications over several days across `veh_9S0001` and `veh_9S0002`, mixed read/unread, all 10 types with deep links (including valid trip/session IDs and one non-existent `trp_missing_999`).
  - Supports `GET /notifications` (`vehicleId`, `read`, `category`, `from`, `to`, `page`, `pageSize`, `sort`), `GET /notifications/unread-count`, `POST /notifications/read-all`, `GET /notifications/{id}`, and `PATCH /notifications/{id}`.
