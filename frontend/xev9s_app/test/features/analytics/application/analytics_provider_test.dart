import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/features/analytics/application/analytics_provider.dart';
import 'package:xev9s_app/features/analytics/data/analytics_repository.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  void setAuthState(AuthState next) => state = next;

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
  @override
  void updateUserName(String name) {}
}

class _FakeAnalyticsRepository implements AnalyticsRepository {
  final List<(String vehicleId, AnalyticsQuery query)> calls = [];
  Future<AnalyticsSummary> Function(String vehicleId, AnalyticsQuery query)?
      handler;

  @override
  Future<AnalyticsSummary> getSummary(
    String vehicleId,
    AnalyticsQuery query,
  ) {
    calls.add((vehicleId, query));
    if (handler != null) {
      return handler!(vehicleId, query);
    }
    return Future.value(_summaryFor(query.period, tripCount: 5));
  }
}

AnalyticsSummary _summaryFor(
  AnalyticsPeriodType type, {
  int tripCount = 5,
}) {
  return AnalyticsSummary(
    period: AnalyticsPeriod(
      type: type,
      from: DateTime(2026, 11, 10),
      to: DateTime(2026, 11, 16),
    ),
    metrics: AnalyticsSummaryMetrics(
      totalDistanceKm: 100.0,
      tripCount: tripCount,
      totalDrivingTimeSeconds: 3600,
      averageSpeedKmh: 50.0,
      totalEnergyKwh: 18.0,
      efficiencyKwhPer100Km: 18.0,
    ),
    trend: const AnalyticsTrend.empty(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('defaults to WEEK and loads summary for selected vehicle', () async {
    final repo = _FakeAnalyticsRepository();
    final container = ProviderContainer(
      overrides: [
        analyticsRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    final state = await container.read(analyticsProvider.future);

    expect(state.query.period, AnalyticsPeriodType.week);
    expect(state.summary?.metrics.tripCount, 5);
    expect(repo.calls.last.$1, 'veh_1');
  });

  test('setPreset and setCustomRange update query and validate range', () async {
    final repo = _FakeAnalyticsRepository();
    final container = ProviderContainer(
      overrides: [
        analyticsRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(analyticsProvider.future);

    await container
        .read(analyticsProvider.notifier)
        .setPreset(AnalyticsPeriodType.month);
    expect(
      container.read(analyticsProvider).value?.query.period,
      AnalyticsPeriodType.month,
    );

    final invalidErr = await container
        .read(analyticsProvider.notifier)
        .setCustomRange(
          DateTime(2026, 11, 20),
          DateTime(2026, 11, 10),
          now: DateTime(2026, 11, 30),
        );
    expect(invalidErr, isNotNull);

    final validErr = await container
        .read(analyticsProvider.notifier)
        .setCustomRange(
          DateTime(2026, 11, 1),
          DateTime(2026, 11, 5),
          now: DateTime(2026, 11, 30),
        );
    expect(validErr, isNull);
    expect(
      container.read(analyticsProvider).value?.query.period,
      AnalyticsPeriodType.custom,
    );
  });

  test('ignores out-of-order responses when a newer query completes first',
      () async {
    final dayCompleter = Completer<AnalyticsSummary>();
    final monthCompleter = Completer<AnalyticsSummary>();
    final repo = _FakeAnalyticsRepository()
      ..handler = (vehicleId, query) {
        if (query.period == AnalyticsPeriodType.day) {
          return dayCompleter.future;
        }
        if (query.period == AnalyticsPeriodType.month) {
          return monthCompleter.future;
        }
        return Future.value(_summaryFor(query.period, tripCount: 3));
      };

    final container = ProviderContainer(
      overrides: [
        analyticsRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(analyticsProvider.future);

    final dayFuture = container
        .read(analyticsProvider.notifier)
        .setPreset(AnalyticsPeriodType.day);
    final monthFuture = container
        .read(analyticsProvider.notifier)
        .setPreset(AnalyticsPeriodType.month);

    monthCompleter.complete(_summaryFor(AnalyticsPeriodType.month, tripCount: 22));
    await monthFuture;

    dayCompleter.complete(_summaryFor(AnalyticsPeriodType.day, tripCount: 1));
    await dayFuture;

    final current = container.read(analyticsProvider).value!;
    expect(current.query.period, AnalyticsPeriodType.month);
    expect(current.summary?.metrics.tripCount, 22);
  });

  test('refresh keeps previous data visible when an error occurs', () async {
    var shouldThrow = false;
    final repo = _FakeAnalyticsRepository()
      ..handler = (vehicleId, query) async {
        if (shouldThrow) {
          throw AppError.noConnection();
        }
        return _summaryFor(query.period, tripCount: 7);
      };

    final container = ProviderContainer(
      overrides: [
        analyticsRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(analyticsProvider.future);

    shouldThrow = true;
    await container.read(analyticsProvider.notifier).refresh();

    final state = container.read(analyticsProvider).value!;
    expect(state.summary?.metrics.tripCount, 7);
    expect(state.refreshError, isA<AppError>());
  });

  test('resets on vehicle change and logout', () async {
    final repo = _FakeAnalyticsRepository();
    final authCtrl = _FakeAuthController();
    final container = ProviderContainer(
      overrides: [
        analyticsRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(() => authCtrl),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(analyticsProvider.future);
    await container
        .read(analyticsProvider.notifier)
        .setPreset(AnalyticsPeriodType.day);
    expect(
      container.read(analyticsProvider).value?.query.period,
      AnalyticsPeriodType.day,
    );

    await container.read(selectedVehicleProvider.notifier).select('veh_2');
    final afterSwitch = await container.read(analyticsProvider.future);
    expect(afterSwitch.query.period, AnalyticsPeriodType.week);

    await authCtrl.logout();
    final afterLogout = await container.read(analyticsProvider.future);
    expect(afterLogout.summary, isNull);
  });
}
