# 📁 Frontend Project Structure — XEV 9S Companion App

```
frontend/
├── requirements.txt                        ← Human-readable dependency reference
├── STRUCTURE.md                            ← This file
└── xev9s_app/
    ├── pubspec.yaml                        ← Dart/Flutter deps config
    ├── pubspec.lock                        ← Locked dependency versions
    ├── analysis_options.yaml               ← Lint rules
    ├── .metadata
    ├── .flutter-plugins-dependencies
    ├── xev9s_app.iml
    ├── README.md
    │
    ├── lib/                                ← Main app source
    │   ├── main.dart                       ← Entry point
    │   │
    │   ├── app/
    │   │   ├── announced_command_ids_provider.dart
    │   │   ├── app.dart                    ← MaterialApp root widget
    │   │   ├── app_shell.dart              ← Nav shell / bottom nav scaffold
    │   │   ├── app_shell_routes.dart
    │   │   ├── global_command_result_listener.dart
    │   │   ├── global_notification_listener.dart
    │   │   ├── notification_banner_coordinator.dart
    │   │   ├── router.dart                 ← go_router route definitions
    │   │   ├── router_redirect.dart
    │   │   └── widgets/                    ← AppBar, nav shell, vehicle switcher pill
    │   │
    │   ├── core/                           ← App-wide infrastructure
    │   │   ├── providers.dart
    │   │   ├── config/
    │   │   │   └── app_config.dart         ← --dart-define env vars (API_BASE_URL, WS_BASE_URL, etc.)
    │   │   ├── constants/
    │   │   │   └── app_constants.dart
    │   │   ├── files/
    │   │   │   └── file_saver_service.dart ← PDF/CSV report download saver
    │   │   ├── network/
    │   │   │   ├── api_client.dart         ← Dio HTTP client setup
    │   │   │   ├── api_error_mapper.dart   ← Error normalization
    │   │   │   ├── api_exception.dart      ← Typed API error model
    │   │   │   ├── api_response.dart       ← Generic response wrapper
    │   │   │   ├── api_response_parser.dart ← Envelope/raw JSON & paged payload parser
    │   │   │   ├── auth_interceptor.dart   ← JWT injection + 401 refresh handling
    │   │   │   ├── error_codes.dart        ← Known API error code constants
    │   │   │   └── token_refresh_helper.dart
    │   │   ├── realtime/
    │   │   │   ├── realtime_service.dart           ← Abstract realtime interface
    │   │   │   ├── web_socket_message_parser.dart  ← WS frame parser & URI builder
    │   │   │   ├── web_socket_realtime_service.dart ← WebSocket (ws://) transport
    │   │   │   ├── polling_realtime_service.dart    ← REST polling transport
    │   │   │   └── realtime_providers.dart          ← Riverpod providers for realtime
    │   │   ├── storage/
    │   │   │   └── token_storage.dart      ← flutter_secure_storage wrapper
    │   │   ├── theme/
    │   │   │   ├── app_theme.dart          ← ThemeData (light/dark)
    │   │   │   └── theme_provider.dart     ← Persisted ThemeMode (SharedPreferences)
    │   │   └── utils/
    │   │       ├── domain_validators.dart
    │   │       ├── formatters.dart         ← Date, number, distance formatters
    │   │       ├── id_generator.dart
    │   │       ├── unit_conversion.dart    ← KM/MILES & C/F conversion helpers
    │   │       ├── unit_formatter.dart     ← App-wide display unit formatting
    │   │       └── validators.dart         ← Form input validators
    │   │
    │   ├── features/                       ← Feature-first modules (all Dart files <= 200 lines)
    │   │   ├── analytics/                  ← UC-07 Driving & energy analytics
    │   │   ├── auth/                       ← Splash, Login, Register, AuthController
    │   │   ├── charging/                   ← UC-04 Charging status, target, schedule, sessions
    │   │   ├── controls/                   ← UC-05 Remote lock/unlock/preconditioning
    │   │   ├── dashboard/                  ← Live telemetry dashboard & view-model
    │   │   ├── location/                   ← UC-03 Live GPS map & stale-location handling
    │   │   ├── notifications/              ← UC-08 Notification feed, detail, unread badge
    │   │   ├── profile/                    ← UC-09 Profile, edit name, preferences & units
    │   │   ├── reports/                    ← UC-07 Async PDF/CSV report request & download
    │   │   ├── trips/                      ← UC-06 Trip list, detail & route map
    │   │   └── vehicles/                   ← Fleet list, 6-digit PIN pairing, handshake, SSoT status
    │   │
    │   └── shared/
    │       └── widgets/                    ← Reusable UI components
    │           ├── async_value_view.dart   ← AsyncValue loading/error/data switcher
    │           ├── confirm_dialog.dart
    │           ├── empty_state.dart
    │           ├── error_view.dart
    │           ├── loading_view.dart
    │           ├── stale_banner.dart       ← "Data may be outdated" banner
    │           └── status_chip.dart        ← Coloured status pill widget
    │
    ├── test/                               ← Unit & widget tests (mirrors lib/)
    │   ├── widget_test.dart
    │   ├── app/
    │   │   └── router_test.dart
    │   ├── core/
    │   │   ├── config/
    │   │   │   └── app_config_test.dart
    │   │   ├── network/
    │   │   │   ├── api_client_test.dart
    │   │   │   ├── api_exception_test.dart
    │   │   │   ├── api_response_test.dart
    │   │   │   ├── auth_interceptor_test.dart
    │   │   │   └── error_codes_test.dart
    │   │   ├── realtime/
    │   │   │   ├── web_socket_realtime_service_test.dart
    │   │   │   ├── polling_realtime_service_test.dart
    │   │   │   └── realtime_providers_test.dart
    │   │   ├── storage/
    │   │   │   └── token_storage_test.dart
    │   │   └── utils/
    │   │       ├── formatters_test.dart
    │   │       └── validators_test.dart
    │   ├── features/
    │   │   ├── auth/
    │   │   │   ├── application/
    │   │   │   │   └── auth_controller_test.dart
    │   │   │   ├── data/
    │   │   │   │   └── auth_repository_test.dart
    │   │   │   ├── domain/
    │   │   │   │   └── auth_models_test.dart
    │   │   │   └── presentation/
    │   │   │       ├── login_page_test.dart
    │   │   │       └── register_page_test.dart
    │   │   ├── dashboard/
    │   │   │   └── presentation/
    │   │   │       ├── dashboard_page_test.dart
    │   │   │       └── dashboard_view_model_test.dart
    │   │   ├── profile/
    │   │   │   └── presentation/
    │   │   │       └── profile_page_test.dart
    │   │   └── vehicles/
    │   │       ├── selected_vehicle_provider_test.dart
    │   │       ├── application/
    │   │       │   ├── vehicles_controller_test.dart
    │   │       │   └── vehicle_status_provider_test.dart
    │   │       ├── data/
    │   │       │   ├── vehicle_repository_test.dart
    │   │       │   └── vehicle_status_repository_test.dart
    │   │       ├── domain/
    │   │       │   ├── realtime_event_test.dart
    │   │       │   ├── vehicle_models_test.dart
    │   │       │   └── vehicle_status_test.dart
    │   │       └── presentation/
    │   │           ├── add_vehicle_page_test.dart
    │   │           ├── vehicles_page_test.dart
    │   │           └── vehicle_switcher_test.dart
    │   └── shared/
    │       └── widgets/
    │           └── widgets_test.dart
    │
    ├── web/                                ← Web target static assets
    │   ├── index.html
    │   ├── manifest.json
    │   ├── favicon.png
    │   └── icons/
    │       ├── Icon-192.png
    │       ├── Icon-512.png
    │       ├── Icon-maskable-192.png
    │       └── Icon-maskable-512.png
    │
    ├── android/                            ← Android target
    │   ├── app/
    │   │   └── src/
    │   │       └── main/
    │   │           ├── kotlin/com/xev9s/xev9s_app/MainActivity.kt
    │   │           └── AndroidManifest.xml
    │   ├── gradle/wrapper/
    │   │   └── gradle-wrapper.properties
    │   ├── build.gradle / settings.gradle.kts
    │   └── gradle.properties
    │
    ├── windows/                            ← Windows desktop target
    │   └── flutter/ephemeral/
    │       └── .plugin_symlinks/
    │
    └── coverage/
        └── lcov.info                       ← Test coverage report (lcov format)
```

---

## Architecture Notes

### Pattern: Feature-First + Clean Architecture
Each feature under `lib/features/<name>/` follows a 3-layer split:
| Layer | Folder | Responsibility |
|-------|--------|----------------|
| **Presentation** | `presentation/` | Widgets, pages, view-models |
| **Application** | `application/` | Controllers, state providers (Riverpod) |
| **Data / Domain** | `data/` + `domain/` | Repository impl + pure domain models |

### State Management: Riverpod 3.x (`flutter_riverpod: ^3.5.0`)
- `vehicle_status_provider.dart` is the **Single Source of Truth** for all live vehicle data.
- All screens read from `vehicleStatusProvider`; no screen fetches status independently.

### Realtime Transport
Controlled by the `REALTIME_MODE` dart-define at build time:
- `ws` → `WebSocketRealtimeService` (default, `ws://localhost:8000` for FastAPI or `ws://localhost:4011` for mock server)
- `polling` → `PollingRealtimeService` (REST every N seconds, `http://localhost:8000` or `http://localhost:4010` for mock server)
