import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/features/analytics/data/analytics_repository.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';
import 'package:xev9s_app/features/analytics/presentation/analytics_page.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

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

class _FakeAnalyticsRepo implements AnalyticsRepository {
  Future<AnalyticsSummary> Function(AnalyticsQuery query)? onGetSummary;

  @override
  Future<AnalyticsSummary> getSummary(String vehicleId, AnalyticsQuery query) {
    if (onGetSummary != null) return onGetSummary!(query);
    return Future.value(_populatedSummary(query.period));
  }
}

AnalyticsSummary _populatedSummary(AnalyticsPeriodType type) {
  return AnalyticsSummary(
    period: AnalyticsPeriod(
      type: type,
      from: DateTime(2026, 11, 10),
      to: DateTime(2026, 11, 16),
    ),
    metrics: const AnalyticsSummaryMetrics(
      totalDistanceKm: 124.5,
      tripCount: 8,
      totalDrivingTimeSeconds: 5400,
      averageSpeedKmh: null,
      totalEnergyKwh: 21.3,
      efficiencyKwhPer100Km: 17.1,
    ),
    trend: AnalyticsTrend(
      granularity: Granularity.day,
      points: [
        TrendPoint(
          date: DateTime(2026, 11, 10),
          energyKwh: 5.2,
          distanceKm: 30.1,
          tripIds: const ['trp_1'],
        ),
        TrendPoint(
          date: DateTime(2026, 11, 11),
          energyKwh: null,
          distanceKm: null,
        ),
        TrendPoint(
          date: DateTime(2026, 11, 12),
          energyKwh: 3.4,
          distanceKm: 20.0,
          tripIds: const ['trp_2', 'trp_3'],
        ),
      ],
    ),
  );
}

Widget _buildTestApp(
  _FakeAnalyticsRepo repo, {
  Size size = const Size(400, 800),
}) {
  return ProviderScope(
    overrides: [
      analyticsRepositoryProvider.overrideWithValue(repo),
      authControllerProvider.overrideWith(_FakeAuthController.new),
      selectedVehicleProvider.overrideWith(() => _FixedVehicleNotifier('veh_1')),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: const AnalyticsPage(),
      ),
    ),
  );
}

class _FixedVehicleNotifier extends SelectedVehicleNotifier {
  _FixedVehicleNotifier(this._id);
  final String _id;

  @override
  String? build() => _id;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows loading then populated cards with units and Unavailable for null',
      (tester) async {
    final completer = Completer<AnalyticsSummary>();
    final repo = _FakeAnalyticsRepo()..onGetSummary = (_) => completer.future;

    await tester.pumpWidget(_buildTestApp(repo));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(_populatedSummary(AnalyticsPeriodType.week));
    await tester.pumpAndSettle();

    expect(find.text('124.5 km'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('1h 30m'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('21.3 kWh'), findsOneWidget);
    expect(find.text('17.1 kWh/100 km'), findsOneWidget);
    expect(find.byKey(const Key('analytics_bar_chart')), findsOneWidget);
  });

  testWidgets('shows error view with Retry on failure and recovers',
      (tester) async {
    var fail = true;
    final repo = _FakeAnalyticsRepo()
      ..onGetSummary = (q) async {
        if (fail) throw AppError.noConnection();
        return _populatedSummary(q.period);
      };

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('124.5 km'), findsOneWidget);
  });

  testWidgets('shows empty state and hides chart when tripCount == 0',
      (tester) async {
    final repo = _FakeAnalyticsRepo()
      ..onGetSummary = (q) async => AnalyticsSummary(
            period: AnalyticsPeriod(
              type: q.period,
              from: DateTime(2026, 11, 10),
              to: DateTime(2026, 11, 16),
            ),
            metrics: const AnalyticsSummaryMetrics(tripCount: 0),
            trend: const AnalyticsTrend.empty(),
          );

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('analytics_empty_state')), findsOneWidget);
    expect(find.text('No trips in this period'), findsOneWidget);
    expect(find.byKey(const Key('analytics_bar_chart')), findsNothing);
    expect(find.byKey(const Key('analytics_summary_grid')), findsNothing);
  });

  testWidgets('switches period, toggles metric, and toggles View as table',
      (tester) async {
    final requested = <AnalyticsPeriodType>[];
    final repo = _FakeAnalyticsRepo()
      ..onGetSummary = (q) async {
        requested.add(q.period);
        return _populatedSummary(q.period);
      };

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('analytics_period_month')));
    await tester.pumpAndSettle();
    expect(requested, [AnalyticsPeriodType.week, AnalyticsPeriodType.month]);

    await tester.ensureVisible(
      find.byKey(const Key('analytics_metric_toggle')),
    );
    await tester.tap(find.text('Distance (km)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('analytics_view_table_toggle')),
    );
    await tester.tap(find.byKey(const Key('analytics_view_table_toggle')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('analytics_trend_table')), findsOneWidget);
    expect(find.text('5.2 kWh'), findsOneWidget);

    await tester.tap(find.text('10 Nov 2026'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('analytics_selected_point_panel')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('analytics_view_single_trip_btn')),
      findsOneWidget,
    );
  });

  testWidgets('renders two-column layout at >= 720px', (tester) async {
    final repo = _FakeAnalyticsRepo();
    await tester.pumpWidget(
      _buildTestApp(repo, size: const Size(1024, 800)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('analytics_summary_grid')), findsOneWidget);
    expect(find.byKey(const Key('analytics_trend_card')), findsOneWidget);
  });
}
