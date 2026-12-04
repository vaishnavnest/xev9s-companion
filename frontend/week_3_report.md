# Weekly Project Status Report — Week 3
## XEV 9S Companion Application

| Field | Details |
|---|---|
| **Project Name** | XEV 9S Companion Application (Flutter Companion Application) |
| **Reporting Period** | November 30, 2026 – December 4, 2026 |
| **Prepared By** | Vyshnav M S |
| **Role** | Software Engineer Intern |
| **Competency** | Software and Digital Intelligence |
| **Report Date** | December 4, 2026 |

---

## 1. Summary of Prior Weeks (Weeks 1–2)

- **Week 1:** Core Clean Architecture foundation, Riverpod 3.x state management, Dio `ApiClient` + `AuthInterceptor`, `TokenStorage`, Authentication (`SplashPage`, `LoginPage`, `RegisterPage`), Vehicle Management (`VehiclesPage`, `AddVehiclePage`, `VehicleSwitcherSheet`), and Live Dashboard (`vehicleStatusProvider`).
- **Week 2:** Vehicle Location & Tracking (UC-03), Charging Management & Session History (UC-04), Remote Vehicle Controls (UC-05), and Trips & Driving History (UC-06).

---

## 2. Week 3 Completed Features

### 2.1 Driving & Energy Analytics & Reports (UC-07)
- **Analytics Dashboard (`AnalyticsPage` / `AnalyticsViewModel`):** Summary metric cards, interactive `fl_chart` trend bar chart + accessible data table toggle (`AnalyticsTrendChart`), period presets (`day`, `week`, `month`, `custom`), and trip drill-down navigation.
- **Reports (`ReportsPage` / `ReportRequestSheet`):** Asynchronous PDF/CSV report generation, polling with backoff, and file download handling (`Content-Disposition`).

### 2.2 Notifications & Live Alerts (UC-08)
- **Notifications Feed & Detail (`NotificationsPage` / `NotificationDetailPage`):** Paginated notification history, read/unread state, bulk/individual delete, unread count badge in `AppShell` / `XevAppBar`, and live WebSocket `notification.created` banners (`GlobalNotificationListener`) with burst collapsing and deep-link navigation.

### 2.3 Profile, Preferences & App-Wide Units (UC-09)
- **Profile Overview (`ProfilePage`):** Account card (initials squircle avatar, read-only copyable email, member-since date, fleet count), interactive Vehicles card, Preferences summary card (`SYNCHRONIZED` badge, Distance/Temp mini tiles, low-battery & alerts summary), and destructive-confirmed Log out flow.
- **Edit Profile (`EditProfilePage`):** Validated name editing (`PATCH /users/me`) with server field error mapping, read-only email indicator, unsaved-changes discard guard, and immediate `AuthController` user sync.
- **Preferences (`PreferencesPage`):**
  - **Low-battery alert:** Configurable threshold slider (`5%–50%`, step `5%`, default `20%`), disabled when `LOW_BATTERY` alerts are off; wired into `lowBatteryThresholdProvider` for dashboard battery-level fallback.
  - **Units:** `DistanceUnit` (`KM` / `MILES`) and `TemperatureUnit` (`CELSIUS` / `FAHRENHEIT`) with live conversion preview, local `SharedPreferences` cache (`PreferencesCache`, cleared on logout), and `canSave` guard on initial `GET` failure.
  - **Appearance:** Theme selector (`System` default, `Light`, `Dark`) moved into Preferences and persisted locally via `themeModeProvider` (`xev9s_theme_mode`); removed redundant theme toggles from `XevAppBar` and the mobile `More` sheet.
  - **Notifications:** Grouped category toggles (`Battery`, `Charging`, `Vehicle`, `Remote operation`, `Connectivity`) with `x of y on` counts, `Turn all on / off`, sticky `Discard / Save Changes` bar, and unsaved-changes guard.
- **App-Wide Unit Formatting (`UnitFormatter` / `unit_conversion.dart`):** Display-only conversion across Dashboard, Trips (list & detail), and Analytics (summary cards, chart axes, tooltips, table, and semantics) while preserving `"-" ` for `null` values and `"Reports use kilometres."` note on `ReportRequestSheet`.
- **Dynamic `AppShell` Title:** Updates app bar title to `Preferences` on `/profile/preferences` and `Edit Profile` on `/profile/edit`.

### 2.4 Vehicle Selection UI/UX & Handshake Animation
- **My Vehicles Redesign (`VehiclesPage` / `VehicleCard`):** Updated to Stitch design with `REGISTERED FLEET` header, `Active Vehicle` / `Standby` pill badges, `VIN / ID` monospace chip, custom-painted `EvSilhouetteIcon`, and `+ Add Vehicle` card button.
- **App-Wide Telemetry Handshake (`switchVehicleWithHandshake`):** Animated HUD modal with gliding EV silhouette, cyan headlight beam, progress bar, and `"Vehicle Synced & Active"` confirmation across `VehiclesPage`, `VehicleSwitcherSheet`, and `ProfilePage`.
- **Scope Cleanup:** Removed vehicle nickname editing, optional friendly-name field on `AddVehiclePage`, vehicle removal actions/repository, and `PATCH`/`DELETE /vehicles/{id}` handlers from `scripts/mock_server.py`.

### 2.5 End-to-End Integration, API Contract Alignment & Quality Hardening
- **Frontend–Backend Contract Alignment:** Resolved integration audit items across REST and WebSocket layers (`101c9f6`, `4605752`, `46f2f99`), including `/users/me`, `/users/me/preferences`, `/notifications/*`, `notification.created` user-scoped WebSocket pushes, `connectivity.changed` events, and `connectivity_status` / `is_stale` fields on `TelemetryResponse` (parsed cleanly in both camelCase and snake_case).
- **200-Line File Limit Enforcement:** Enforced `<= 200` lines across all Flutter Dart files under `frontend/xev9s_app/lib` (PR **#84**, `1357ea1`) and Python source files via `scripts/check_line_limit.py` in `.github/workflows/ci.yml`.
- **E2E Integration & CI/CD Updates:** Hardened `.github/workflows/e2e-integration.yml` (PRs **#82**, **#86**) with live MongoDB + Mosquitto + FastAPI + Simulator + Flutter Web checks (`scripts/e2e_tests.py`, `scripts/e2e_ws.py`), and added common API contract parity validation (`scripts/check_api_contract.py`) to `.github/workflows/ci.yml`.

---

## 3. Repository & Pull Request Summary

| Item | Details |
|---|---|
| **Repository** | `https://github.com/vaishnavnest/xev9s-companion` |
| **Active Feature Branch** | `feature/profile` (merged `dev` at `4263927`) |
| **Merged in Week 3** | PRs **#64**, **#65**, **#66**, **#68**, **#78**, **#81**, **#82**, **#83**, **#84**, **#85**, **#86** |

---

## 4. Verification & Quality Gates

- **CI Pipeline (`.github/workflows/ci.yml`):** `flutter analyze`, `flutter test --coverage` (>= 70% line coverage gate), 200-line limit check on all Dart and Python source files, `ruff check .`, `pytest` (>= 70% line coverage gate), `scripts/check_api_contract.py` (`docs/openapi.yaml` <-> FastAPI parity), and security scans (`Gitleaks`, `Semgrep`, `Trivy`).
- **E2E Integration (`.github/workflows/e2e-integration.yml`):** Live end-to-end verification across MongoDB, Mosquitto MQTT, FastAPI Backend, Vehicle Simulator (`XEV9S000007`), and Nginx-proxied Flutter Web.
- **Mock Server:** `scripts/mock-gateway.js` extended with stateful `/users/me` and `/users/me/preferences` endpoints (`FAIL_PREFS_GET=1` / `x-fail-prefs-get: 1`).
