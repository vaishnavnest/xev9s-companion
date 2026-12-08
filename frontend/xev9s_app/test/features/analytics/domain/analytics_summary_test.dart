import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';

void main() {
  group('AnalyticsSummary.fromJson', () {
    test('parses full camelCase payload with trend points', () {
      final summary = AnalyticsSummary.fromJson({
        'period': {'type': 'week', 'from': '2026-11-10', 'to': '2026-11-16'},
        'summary': {
          'totalDistanceKm': 124.5,
          'tripCount': 8,
          'totalDrivingTimeSeconds': 10800,
          'averageSpeedKmh': 41.5,
          'totalEnergyKwh': 21.3,
          'efficiencyKwhPer100Km': 17.1,
        },
        'trend': {
          'granularity': 'day',
          'points': [
            {
              'date': '2026-11-10',
              'energyKwh': 3.1,
              'distanceKm': 18.2,
              'tripIds': ['t1', 't2'],
            },
            {
              'date': '2026-11-11',
              'energyKwh': null,
              'distanceKm': null,
              'tripIds': <String>[],
            },
          ],
        },
      });

      expect(summary.isEmpty, isFalse);
      expect(summary.period.type, AnalyticsPeriodType.week);
      expect(summary.metrics.tripCount, 8);
      expect(summary.metrics.totalDistanceKm, 124.5);
      expect(summary.metrics.efficiencyKwhPer100Km, 17.1);
      expect(summary.trend.granularity, Granularity.day);
      expect(summary.trend.points.length, 2);
      expect(summary.trend.points[0].tripIds, ['t1', 't2']);
      expect(summary.trend.points[1].energyKwh, isNull);
      expect(summary.trend.points[1].distanceKm, isNull);
    });

    test('preserves nulls on empty period and never coerces null to 0', () {
      final summary = AnalyticsSummary.fromJson({
        'period': {'type': 'custom', 'from': '2020-01-01', 'to': '2020-01-07'},
        'summary': {
          'totalDistanceKm': null,
          'tripCount': 0,
          'totalDrivingTimeSeconds': null,
          'averageSpeedKmh': null,
          'totalEnergyKwh': null,
          'efficiencyKwhPer100Km': null,
        },
      });

      expect(summary.isEmpty, isTrue);
      expect(summary.metrics.totalDistanceKm, isNull);
      expect(summary.metrics.totalDrivingTimeSeconds, isNull);
      expect(summary.metrics.averageSpeedKmh, isNull);
      expect(summary.metrics.totalEnergyKwh, isNull);
      expect(summary.metrics.efficiencyKwhPer100Km, isNull);
      expect(summary.trend.points, isEmpty);
      expect(summary.trend.granularity, Granularity.unknown);
    });

    test('maps unknown granularity safely', () {
      final summary = AnalyticsSummary.fromJson({
        'period': {'type': 'DAY', 'from': '2026-11-10', 'to': '2026-11-10'},
        'summary': {'tripCount': 1},
        'trend': {'granularity': 'QUARTER', 'points': []},
      });
      expect(summary.period.type, AnalyticsPeriodType.day);
      expect(summary.trend.granularity, Granularity.unknown);
    });

    test('throws FormatException when tripCount or period is missing', () {
      expect(
        () => AnalyticsSummary.fromJson({
          'period': {'type': 'week', 'from': '2026-11-10', 'to': '2026-11-16'},
          'summary': <String, dynamic>{},
        }),
        throwsFormatException,
      );
      expect(
        () => AnalyticsSummary.fromJson({
          'summary': {'tripCount': 1},
        }),
        throwsFormatException,
      );
      expect(
        () => AnalyticsSummary.fromJson({
          'period': {'type': 'week', 'from': '2026-11-10', 'to': '2026-11-16'},
          'summary': {'tripCount': -1},
        }),
        throwsFormatException,
      );
      expect(
        () => AnalyticsSummary.fromJson({
          'period': {'type': 'invalid', 'from': '2026-11-10', 'to': '2026-11-16'},
          'summary': {'tripCount': 1},
        }),
        throwsFormatException,
      );
    });
  });

  group('AnalyticsQuery.toQueryParameters', () {
    test('presets send only period', () {
      expect(
        const AnalyticsQuery.preset(AnalyticsPeriodType.week).toQueryParameters(),
        {'period': 'WEEK'},
      );
      expect(
        const AnalyticsQuery.preset(AnalyticsPeriodType.day).toQueryParameters(),
        {'period': 'DAY'},
      );
    });

    test('custom sends local yyyy-MM-dd dates', () {
      final query = AnalyticsQuery.custom(
        from: DateTime(2026, 11, 1, 15, 30),
        to: DateTime(2026, 11, 7, 22, 10),
      );
      expect(query.toQueryParameters(), {
        'period': 'CUSTOM',
        'from': '2026-11-01',
        'to': '2026-11-07',
      });
    });
  });
}
