import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/constants/app_constants.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/core/providers.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/dashboard/presentation/dashboard_view_model.dart';
import 'package:xev9s_app/features/profile/application/preferences_provider.dart';
import 'package:xev9s_app/features/profile/data/preferences_repository.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  @override
  void updateUserName(String name) {}
  @override
  Future<void> checkSession() async {}
  @override
  Future<void> login(String identifier, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> register(String name, String email, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> logout() async => state = const AuthUnauthenticated();
  @override
  Future<void> handleSessionExpired() async {}
  @override
  void consumeSessionExpiredReason() {}
}

class _FakePreferencesRepository implements PreferencesRepository {
  Preferences? serverPrefs = Preferences.defaults();
  Completer<Preferences>? pendingGet;
  Object? getError;
  Object? saveError;
  Preferences? lastSavedBody;

  @override
  Future<Preferences> getPreferences() async {
    if (pendingGet != null) return pendingGet!.future;
    if (getError != null) throw getError!;
    return serverPrefs!;
  }

  @override
  Future<Preferences> savePreferences(Preferences preferences) async {
    if (saveError != null) throw saveError!;
    lastSavedBody = preferences;
    serverPrefs = preferences;
    return preferences;
  }
}

void main() {
  group('preferencesProvider & unitPreferencesProvider', () {
    test('startup emits cached units first, then server load replaces them', () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.prefKeyDistanceUnit: 'MILES',
        AppConstants.prefKeyTemperatureUnit: 'FAHRENHEIT',
        AppConstants.prefKeyLowBatteryThreshold: 35,
      });
      final sp = await SharedPreferences.getInstance();
      final completer = Completer<Preferences>();
      final repo = _FakePreferencesRepository()..pendingGet = completer;

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          preferencesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      // Before server responds, unitPreferencesProvider has cached units.
      expect(
        container.read(unitPreferencesProvider),
        const UnitPreferences(
          distance: DistanceUnit.miles,
          temperature: TemperatureUnit.fahrenheit,
        ),
      );
      expect(container.read(lowBatteryThresholdProvider), 35);

      // Kick off load and complete with server values (KM / CELSIUS / 15).
      final future = container.read(preferencesProvider.future);
      completer.complete(
        Preferences.defaults().copyWith(
          notifications: NotificationPreferences.defaults()
              .copyWith(lowBatteryThresholdPercent: 15),
          units: const UnitPreferences(
            distance: DistanceUnit.km,
            temperature: TemperatureUnit.celsius,
          ),
        ),
      );
      await future;

      expect(
        container.read(unitPreferencesProvider),
        const UnitPreferences(
          distance: DistanceUnit.km,
          temperature: TemperatureUnit.celsius,
        ),
      );
      expect(container.read(lowBatteryThresholdProvider), 15);
      expect(sp.getString(AppConstants.prefKeyDistanceUnit), 'KM');
    });

    test('GET failure keeps canSave false and retryLoad recovers', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final repo = _FakePreferencesRepository()
        ..getError = const AppError(
          code: ApiErrorCode.internalError,
          message: 'Server error',
          retryable: true,
        );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          preferencesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(preferencesProvider, (_, _) {});
      addTearDown(sub.close);

      Object? caught;
      try {
        await container.read(preferencesProvider.future);
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<AppError>());
      expect(container.read(preferencesProvider.notifier).canSave, isFalse);

      // Attempt save while canSave is false -> no-op
      final blocked = await container
          .read(preferencesProvider.notifier)
          .save(Preferences.defaults());
      expect(blocked, isFalse);

      // Fix server and retryLoad
      repo.getError = null;
      await container.read(preferencesProvider.notifier).retryLoad();
      expect(container.read(preferencesProvider.notifier).canSave, isTrue);
    });

    test('save sends full object, updates cache, and resetOnLogout clears cache', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final repo = _FakePreferencesRepository();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          preferencesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(preferencesProvider.future);

      final updated = Preferences.defaults().copyWith(
        notifications: NotificationPreferences.defaults()
            .copyWith(lowBatteryThresholdPercent: 30),
        units: const UnitPreferences(
          distance: DistanceUnit.miles,
          temperature: TemperatureUnit.fahrenheit,
        ),
      );

      final ok =
          await container.read(preferencesProvider.notifier).save(updated);
      expect(ok, isTrue);
      expect(repo.lastSavedBody, updated);
      expect(container.read(unitPreferencesProvider), updated.units);
      expect(sp.getString(AppConstants.prefKeyDistanceUnit), 'MILES');
      expect(sp.getInt(AppConstants.prefKeyLowBatteryThreshold), 30);

      // Save failure preserves state
      repo.saveError = const AppError(
        code: ApiErrorCode.internalError,
        message: 'Save failed',
      );
      final failed = await container
          .read(preferencesProvider.notifier)
          .save(Preferences.defaults());
      expect(failed, isFalse);
      expect(container.read(unitPreferencesProvider), updated.units);

      // Logout clears cache and resets units
      await container.read(preferencesProvider.notifier).resetOnLogout();
      expect(sp.getString(AppConstants.prefKeyDistanceUnit), isNull);
      expect(sp.getInt(AppConstants.prefKeyLowBatteryThreshold), isNull);
      expect(container.read(unitPreferencesProvider), const UnitPreferences());
    });
  });

  group('lowBatteryThreshold fallback on DashboardViewModel', () {
    test('uses user threshold when server battery.level is null, server wins when present', () {
      final noLevelStatus = VehicleStatus(
        vehicleId: 'v1',
        vehicleState: VehicleState.parked,
        connectivity: ConnectivityStatus.online,
        battery: const BatterySummary(percent: 28),
        lastUpdatedAt: DateTime(2026, 11, 24),
      );
      final vmDefault = DashboardViewModel(status: noLevelStatus);
      expect(vmDefault.effectiveBatteryLevel, BatteryLevel.normal);

      final vmCustom = DashboardViewModel(
        status: noLevelStatus,
        lowBatteryThresholdPercent: 30,
      );
      expect(vmCustom.effectiveBatteryLevel, BatteryLevel.warning);

      // Server-provided level still wins
      final serverNormalStatus = VehicleStatus(
        vehicleId: 'v1',
        vehicleState: VehicleState.parked,
        connectivity: ConnectivityStatus.online,
        battery: const BatterySummary(percent: 10, level: BatteryLevel.normal),
        lastUpdatedAt: DateTime(2026, 11, 24),
      );
      final vmServerWins = DashboardViewModel(
        status: serverNormalStatus,
        lowBatteryThresholdPercent: 40,
      );
      expect(vmServerWins.effectiveBatteryLevel, BatteryLevel.normal);
    });
  });
}
