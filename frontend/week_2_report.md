# Weekly Project Status Report — Week 2
## XEV 9S Companion Application

| Field | Details |
|---|---|
| **Project Name** | XEV 9S Companion Application (Flutter Companion Application) |
| **Reporting Period** | November 23, 2026 – November 27, 2026 |
| **Prepared By** | Vyshnav M S |
| **Role** | Software Engineer Intern |
| **Competency** | Software and Digital Intelligence |
| **Report Date** | November 27, 2026 |

---

## 1. Summary of Week 1 (Nov 16 – Nov 20, 2026)

During Week 1, the core frontend foundation and primary vehicle onboarding/monitoring flows were established and verified (175 passing tests across 34 suites, 81.55% line coverage, 0 analyzer/security findings):

- **Foundation, Networking & Core Services:** Feature-First Clean Architecture with Riverpod, `--dart-define` `AppConfig`, Dio `ApiClient` with `AuthInterceptor` (JWT Bearer injection & 401 session reset), `TokenStorage` via `flutter_secure_storage`, light/dark `AppTheme`, and shared UI components (`AsyncValueView`, `EmptyState`, `StaleBanner`, `StatusChip`, `ConfirmDialog`).
- **Authentication & Session Management:** `SplashPage` token validation, `LoginPage` and `RegisterPage` with inline validation, and `AuthController` session lifecycle with cache invalidation on logout.
- **Vehicle Management & Switcher:** `VehiclesPage`, `AddVehiclePage` (VIN + 6-digit pairing code), `selectedVehicleProvider` single source of truth, and `VehicleSwitcherSheet`.
- **Live Vehicle Dashboard:** Battery SoC % gauge, range, real-time WebSocket + polling telemetry via `vehicleStatusProvider`, 30-second freshness ticker, diagnostics (TPMS, odometer, speed, gear mode, temperatures), and quick control entry points.

---

## 2. Week 2 Completed Features

### 2.1 Vehicle Location & Tracking (UC-03)
- **Map & Location Screen (`LocationPage` / `LocationViewModel`):** Interactive OpenStreetMap view via shared `AppMap` widget with auto-follow toggle, collapsible detail panel, and 30-second relative timestamp ticker.
- **Live & Last-Known Position (`VehicleLocationNotifier`):** Subscribes to both `vehicle.location` and `vehicle.status` coordinate updates, enforcing timestamp ordering and coordinate bounds (`latitude` $\in [-90, 90]$, `longitude` $\in [-180, 180]$).
- **Offline & Empty States:** Transitions `isCurrent` to `false` when offline ("Last known position" + `StaleBanner`), handles null coordinates cleanly with `EmptyState`, and triggers reverse-geocoded address lookup (`description`) when missing or when the vehicle moves beyond threshold.

### 2.2 Charging Management & Session History (UC-04)
- **Charging Overview (`ChargingPage` / `ChargingViewProvider`):** Displays live connection/charging state, power (kW), battery SoC, and live-ticking session duration.
- **10-Segment Capsule Progress Bar (`ChargingProgressBar`):** Dynamic color tiers (Red $\le 20\%$, Amber $21\text{–}40\%$, Teal $41\text{–}75\%$, Emerald $> 75\%$) with an organic power-surge animation while actively charging.
- **Target SoC & Recurring Schedule (`TargetSliderSheet` / `ScheduleEditorSheet`):** Interactive target percentage configuration and weekly schedule management (`PUT /vehicles/{id}/charging/preferences` via `ChargingRepository`).
- **Realtime Sync & Session History (`ChargingOverviewNotifier`, `ChargingSessionsPage`, `ChargingSessionDetailPage`):** Reconciles `charging.updated` / `charging_update` WebSocket events and `vehicle.status` transitions, automatically invalidating `chargingSessionsProvider` on session completion/change, with paginated session history and detailed session views.

### 2.3 Remote Vehicle Controls (UC-05)
- **Controls UI (`ControlsPage` / `ControlsViewModel`):** Redesigned with an animated rocker-switch UI for **Door Lock / Unlock** and **Cabin Preconditioning Start / Stop**, paired with `ConfirmDialog` safety prompts and offline/availability gating (`ControlAvailabilityProvider`).
- **Command Lifecycle & Reliability (`CommandTrackerNotifier` / `CommandStatusMachine`):** Enforces monotonic state transitions (`SUBMITTED` $\to$ `ACCEPTED` $\to$ `EXECUTING` $\to$ `SUCCEEDED` / `FAILED` / `TIMED_OUT`), `Idempotency-Key` generation, and per-vehicle concurrent tracking (`ActiveCommandCard`).
- **Realtime Updates & Command History (`ControlsHistoryPage`):** Consumes `command.updated` / `command_updated` WebSocket pushes and `onResync` signals to update active commands and refresh vehicle state upon completion, alongside a paginated command history view.

### 2.4 Trips & Driving History (UC-06)
- **Paginated Trip List (`TripsPage` / `TripsNotifier`):** Day-grouped trip history with infinite scroll, status filters (`ongoing`, `completed`, etc.), and preset/custom UTC date-range filtering.
- **Trip Detail & Route Map (`TripDetailPage` / `TripDetailNotifier`):** Displays trip summary metrics (`distance_km`, `duration_seconds`, `average_speed_kmh`, `energy_consumed_kwh`), live elapsed ticker for ongoing trips, and an `AppMap` route polyline with `fitBounds` and start/end markers.
- **Realtime Trip Updates:** Auto-refreshes visible ongoing trip screens on a periodic timer, and refreshes immediately on `trip.completed` WebSocket events, `vehicle.status` transitions (`DRIVING` $\to$ non-driving), and `onResync`.

---

## 3. Repository and Pull Request Links

| Item | Details |
|---|---|
| **Repository** | `https://github.com/vaishnavnest/xev9s-companion` |

### Feature Pull Requests Merged in Week 2

| PR | Title / Scope | Target | Status |
|---|---|---|---|
| **[#32](https://github.com/vaishnavnest/xev9s-companion/pull/32)** | Vehicle location tracking (UC-03): map view, `VehicleLocationNotifier`, and reverse geocoding | `dev` | Merged |
| **[#34](https://github.com/vaishnavnest/xev9s-companion/pull/34)**, **[#36](https://github.com/vaishnavnest/xev9s-companion/pull/36)** | Charging management (UC-04): overview, animated progress bar, target/schedule sheets, and session history | `dev` | Merged |
| **[#37](https://github.com/vaishnavnest/xev9s-companion/pull/37)** | Vehicle telemetry ingestion and dashboard updates | `dev` | Merged |
| **[#38](https://github.com/vaishnavnest/xev9s-companion/pull/38)** | Remote vehicle controls (UC-05): lock/unlock, climate preconditioning, command tracker, and history | `dev` | Merged |
| **[#45](https://github.com/vaishnavnest/xev9s-companion/pull/45)** | Trips & History (UC-06): paginated trip list, trip detail route map, filters, and Remote Controls rocker UI | `dev` | Merged |
| **[#46](https://github.com/vaishnavnest/xev9s-companion/pull/46)** | Backend remote vehicle command processing and MQTT command handler | `dev` | Merged |
| **[#51](https://github.com/vaishnavnest/xev9s-companion/pull/51)** | Backend charging management and session lifecycle | `dev` | Merged |
| **[#52](https://github.com/vaishnavnest/xev9s-companion/pull/52)** | Backend vehicle location management | `dev` | Merged |
| **[#53](https://github.com/vaishnavnest/xev9s-companion/pull/53)** | Backend trip detection and lifecycle management | `dev` | Merged |
| **[#35](https://github.com/vaishnavnest/xev9s-companion/pull/35)**, **[#47](https://github.com/vaishnavnest/xev9s-companion/pull/47)**, **[#49](https://github.com/vaishnavnest/xev9s-companion/pull/49)** | Container image build pipeline, SBOM/Trivy scanning, and AWS/LocalStack simulation report worker | `dev` | Merged |

---

## 4. CI, Test Results & Coverage

> [!NOTE]
> `flutter` CLI is not available in this local sandbox environment; exact Week 2 `flutter analyze`, `flutter test --coverage`, and `lcov.info` numbers should be copied from the latest `flutter-verify` job on GitHub Actions (`.github/workflows/ci.yml`).

### Frontend Test Suite Inventory (Observed in `frontend/xev9s_app/test/`)
Total frontend test suites increased from **34** (Week 1) to **76** test files in Week 2:

| Feature / Module | Test Suites | Key Scope Covered |
|---|---|---|
| **Location (UC-03)** | 5 (+ `app_map_test.dart`) | `VehicleLocationNotifier`, `LocationRepository`, `VehicleLocation` validation, `LocationPage`, `LocationViewModel`, `AppMap` |
| **Charging (UC-04)** | 12 (+ `validators_charging_test.dart`) | `ChargingRepository`, `ChargingOverview`/`Schedule`/`Session`, `ChargingOverviewNotifier`, `ChargingSessionsNotifier`, consistency tests, `ChargingPage`, `ChargingProgressBar`, `TargetSliderSheet`, `ScheduleEditorSheet`, `ChargingSessionsPage`, `ChargingSessionDetailPage` |
| **Remote Controls (UC-05)** | 12 (+ `global_command_result_listener_test.dart`) | `CommandRepository`, `CommandTrackerNotifier`, `CommandStatusMachine`, `CommandSession`, `ControlAvailability`, `ControlsPage`, `ControlsViewModel`, `ActiveCommandCard`, `ControlsHistoryPage`, `CommandHistoryProvider` |
| **Trips (UC-06)** | 8 | `TripRepository`, `TripsNotifier`, `TripDetailNotifier`, `RouteUtils`, `Trip`/`TripDetail` models, `TripsPage`, `TripDetailPage`, `TripsViewModel` |
| **Core, Auth, Vehicles, Dashboard & Shared** | 37 | Routing, `ApiClient`, `AuthInterceptor`, `WebSocketRealtimeService`, `PollingRealtimeService`, Auth, Vehicles, Dashboard, `AppTheme`, shared widgets |

### CI & Security Checks (`.github/workflows/ci.yml`)
- **Flutter Verify (`flutter-verify`):** `flutter analyze` and `flutter test --coverage` with mandatory **70.0%** line coverage gate and HTML artifact upload (`flutter-html-coverage-report`).
- **Backend Verify (`backend-verify`):** FastAPI lint (`ruff`) and `pytest` suite.
- **Security Scan (`security-scan`):** Gitleaks secret scanning, Semgrep SAST (with `.semgrepignore`), and Trivy filesystem/container vulnerability scanning.

---

## 5. Static Analysis & Security Summary

- **Static Analysis:** Enforced via `analysis_options.yaml` (`flutter analyze`) in CI.
- **Security Hardening in Week 2:**
  - Pinned GitHub Actions by commit SHA in CI workflows.
  - Resolved Semgrep and Nginx unprivileged image findings, eliminated pip vendor SBOM false positives in Trivy, and hardened Terraform S3/SQS encryption and public access blocks.
  - Maintained `flutter_secure_storage` token persistence and `Idempotency-Key` protection on remote command submissions.

---

## 6. Unresolved Blockers

- **No unresolved blockers.** All Week 2 frontend features (Location, Charging, Remote Controls, and Trips) are implemented and aligned with the FastAPI backend and MQTT simulator contracts.

---

## 7. Application Screenshots

*(Attach Week 2 screenshots for Location map, Charging overview/target/schedule/sessions, Remote Controls rocker switches/active command/history, and Trips list/detail route map before final submission.)*
