import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';
import 'package:xev9s_app/features/analytics/presentation/analytics_view_model.dart';

void main() {
  group('AnalyticsViewModel', () {
    test('builds summary cards with units and Unavailable for nulls', () {
      const metrics = AnalyticsSummaryMetrics(
        totalDistanceKm: 124.5,
        tripCount: 8,
        totalDrivingTimeSeconds: 5400,
        averageSpeedKmh: null,
        totalEnergyKwh: 21.3,
        efficiencyKwhPer100Km: null,
      );

      final cards = AnalyticsViewModel.buildSummaryCards(metrics);
      final byId = {for (final c in cards) c.id: c.valueText};

      expect(byId['total_distance'], '124.5 km');
      expect(byId['trip_count'], '8');
      expect(byId['driving_time'], '1h 30m');
      expect(byId['average_speed'], 'Unavailable');
      expect(byId['energy_used'], '21.3 kWh');
      expect(byId['efficiency'], 'Unavailable');
    });

    test('formats efficiency with unit when non-null', () {
      expect(AnalyticsViewModel.formatEfficiency(17.14), '17.1 kWh/100 km');
      expect(AnalyticsViewModel.formatEfficiency(null), 'Unavailable');
    });

    test('formats axis labels per granularity', () {
      final d = DateTime(2026, 11, 12, 14, 30);
      expect(AnalyticsViewModel.formatAxisLabel(d, Granularity.hour), '14:30');
      expect(AnalyticsViewModel.formatAxisLabel(d, Granularity.day), '12 Nov');
      expect(
        AnalyticsViewModel.formatAxisLabel(d, Granularity.week),
        'Week of 12 Nov',
      );
    });

    test('maps null trend points to null metricValue and No data tooltip', () {
      final trend = AnalyticsTrend(
        granularity: Granularity.day,
        points: [
          TrendPoint(
            date: DateTime(2026, 11, 10),
            energyKwh: 5.2,
            distanceKm: 30.1,
            tripIds: const ['t1'],
          ),
          TrendPoint(
            date: DateTime(2026, 11, 11),
            energyKwh: null,
            distanceKm: null,
          ),
        ],
      );

      final energyPoints = AnalyticsViewModel.buildTrendPoints(
        trend,
        AnalyticsMetricToggle.energy,
      );
      expect(energyPoints[0].metricValue, 5.2);
      expect(energyPoints[0].tooltipText, contains('5.2 kWh'));
      expect(energyPoints[1].metricValue, isNull);
      expect(energyPoints[1].tooltipText, contains('No data'));
      expect(energyPoints[1].energyLabel, '-');
      expect(energyPoints[1].distanceLabel, '-');

      final summary = AnalyticsViewModel.buildChartSemanticsSummary(
        trend,
        AnalyticsMetricToggle.energy,
      );
      expect(summary, 'Energy by day, highest 5.2 kWh on 10 Nov');
    });

    test('caps visible points by retaining the latest N points', () {
      final points = List.generate(
        80,
        (i) => TrendPoint(
          date: DateTime(2026, 1, 1).add(Duration(days: i)),
          energyKwh: i.toDouble(),
        ),
      );
      final capped = AnalyticsViewModel.capVisiblePoints(points, maxPoints: 60);
      expect(capped.length, 60);
      expect(capped.first.energyKwh, 20.0);
      expect(capped.last.energyKwh, 79.0);
    });

    test('selected point panel action labels reflect trip count', () {
      final none = AnalyticsViewModel.buildSelectedPoint(
        TrendPoint(date: DateTime(2026, 11, 10)),
        Granularity.day,
      );
      expect(none.tripsActionLabel, 'No trips');

      final one = AnalyticsViewModel.buildSelectedPoint(
        TrendPoint(date: DateTime(2026, 11, 10), tripIds: const ['t1']),
        Granularity.day,
      );
      expect(one.tripsActionLabel, 'View trip');

      final many = AnalyticsViewModel.buildSelectedPoint(
        TrendPoint(date: DateTime(2026, 11, 10), tripIds: const ['t1', 't2']),
        Granularity.day,
      );
      expect(many.tripsActionLabel, 'View 2 trips');
    });
  });
}
