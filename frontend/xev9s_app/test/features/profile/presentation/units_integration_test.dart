import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';
import 'package:xev9s_app/features/analytics/presentation/analytics_view_model.dart';
import 'package:xev9s_app/features/dashboard/presentation/dashboard_view_model.dart';
import 'package:xev9s_app/features/profile/application/preferences_provider.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/trips/domain/trip.dart';
import 'package:xev9s_app/features/trips/domain/trip_detail.dart';
import 'package:xev9s_app/features/trips/domain/trip_location.dart';
import 'package:xev9s_app/features/trips/domain/trip_status.dart';
import 'package:xev9s_app/features/trips/presentation/trips_view_model.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';
import 'package:xev9s_app/core/utils/unit_formatter.dart';

void main() {
  group('Units integration across Dashboard, Trips, and Analytics', () {
    testWidgets('switching unitPreferencesProvider to MILES updates Dashboard, Trips, and Analytics and back to KM', (tester) async {
      final status = VehicleStatus(
        vehicleId: 'v1',
        vehicleState: VehicleState.driving,
        connectivity: ConnectivityStatus.online,
        battery: const BatterySummary(percent: 75),
        range: const RangeSummary(estimatedKm: 320.0),
        odometerKm: 1000.0,
        speedKmh: 65.0,
        lastUpdatedAt: DateTime(2026, 11, 24),
      );
      final nullStatus = VehicleStatus(
        vehicleId: 'v1',
        vehicleState: VehicleState.parked,
        connectivity: ConnectivityStatus.online,
        lastUpdatedAt: DateTime(2026, 11, 24),
      );

      final trip = TripDetail(
        trip: Trip(
          tripId: 't1',
          status: TripStatus.completed,
          startedAt: DateTime(2026, 11, 24, 9, 0),
          startLocation: const TripLocation(latitude: 12.9, longitude: 77.5),
          distanceKm: 100.0,
        ),
        averageSpeedKmh: 50.0,
      );

      final summary = AnalyticsSummary(
        period: AnalyticsPeriod(
          type: AnalyticsPeriodType.week,
          from: DateTime(2026, 11, 18),
          to: DateTime(2026, 11, 24),
        ),
        metrics: const AnalyticsSummaryMetrics(
          totalDistanceKm: 100.0,
          tripCount: 4,
          totalDrivingTimeSeconds: 3600,
          averageSpeedKmh: 50.0,
          totalEnergyKwh: 17.1,
          efficiencyKwhPer100Km: 17.1,
        ),
        trend: AnalyticsTrend(
          granularity: Granularity.day,
          points: [
            TrendPoint(
              date: DateTime(2026, 11, 24),
              energyKwh: 17.1,
              distanceKm: 100.0,
              tripIds: const ['t1'],
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                final fmt = ref.watch(unitFormatterProvider);
                final dashVm = DashboardViewModel(status: status, formatter: fmt);
                final nullDashVm =
                    DashboardViewModel(status: nullStatus, formatter: fmt);
                final cards = AnalyticsViewModel.buildSummaryCards(
                  summary.metrics,
                  formatter: fmt,
                );
                return Scaffold(
                  body: Column(
                    children: [
                      Text(dashVm.batteryRangeDisplay),
                      Text(dashVm.odometerDisplay),
                      Text(dashVm.speedDisplay),
                      Text('null:${nullDashVm.batteryRangeDisplay}'),
                      Text(TripsViewModel.distanceLabel(trip.distanceKm, formatter: fmt)),
                      Text(TripsViewModel.averageSpeedLabel(trip.averageSpeedKmh, formatter: fmt)),
                      for (final c in cards) Text('${c.id}:${c.valueText}'),
                      Text(AnalyticsMetricToggle.distance.labelFor(fmt)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default KM
      expect(find.text('320.0 km'), findsOneWidget);
      expect(find.text('1000.0 km'), findsOneWidget);
      expect(find.text('65 km/h'), findsOneWidget);
      expect(find.text('null:-'), findsOneWidget);
      expect(find.text('100.0 km'), findsOneWidget);
      expect(find.text('50 km/h'), findsOneWidget);
      expect(find.text('efficiency:17.1 kWh/100 km'), findsOneWidget);
      expect(find.text('Distance (km)'), findsOneWidget);

      // Switch to MILES
      final ctx = tester.element(find.byType(Scaffold));
      final container = ProviderScope.containerOf(ctx);
      container.read(unitPreferencesProvider.notifier).setUnits(
            const UnitPreferences(distance: DistanceUnit.miles),
          );
      await tester.pumpAndSettle();

      expect(find.text('198.8 mi'), findsOneWidget);
      expect(find.text('621.4 mi'), findsOneWidget);
      expect(find.text('40 mph'), findsOneWidget);
      expect(find.text('null:-'), findsOneWidget);
      expect(find.text('62.1 mi'), findsOneWidget);
      expect(find.text('31 mph'), findsOneWidget);
      expect(find.text('efficiency:27.5 kWh/100 mi'), findsOneWidget);
      expect(find.text('Distance (mi)'), findsOneWidget);

      // Switch back to KM
      container.read(unitPreferencesProvider.notifier).setUnits(
            const UnitPreferences(distance: DistanceUnit.km),
          );
      await tester.pumpAndSettle();
      expect(find.text('320.0 km'), findsOneWidget);
      expect(find.text('efficiency:17.1 kWh/100 km'), findsOneWidget);
    });
  });
}
