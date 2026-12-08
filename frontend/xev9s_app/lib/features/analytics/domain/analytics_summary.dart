import 'package:equatable/equatable.dart';

import 'analytics_period.dart';

export 'analytics_period.dart';

/// Aggregated driving and energy summary metrics.
///
/// Unavailable metrics are `null` and NEVER coerced to `0`.
class AnalyticsSummaryMetrics extends Equatable {
  const AnalyticsSummaryMetrics({
    this.totalDistanceKm,
    required this.tripCount,
    this.totalDrivingTimeSeconds,
    this.averageSpeedKmh,
    this.totalEnergyKwh,
    this.efficiencyKwhPer100Km,
  });

  final double? totalDistanceKm;
  final int tripCount;
  final int? totalDrivingTimeSeconds;
  final double? averageSpeedKmh;
  final double? totalEnergyKwh;
  final double? efficiencyKwhPer100Km;

  factory AnalyticsSummaryMetrics.fromJson(Map<String, dynamic> json) {
    final rawTripCount = json['tripCount'];
    if (rawTripCount is! num) {
      throw const FormatException('Missing or invalid summary.tripCount');
    }
    final tripCount = rawTripCount.toInt();
    if (tripCount < 0) {
      throw FormatException('Invalid negative tripCount: $tripCount');
    }

    return AnalyticsSummaryMetrics(
      totalDistanceKm: toAnalyticsDoubleOrNull(json['totalDistanceKm']),
      tripCount: tripCount,
      totalDrivingTimeSeconds: toAnalyticsIntOrNull(
        json['totalDrivingTimeSeconds'],
      ),
      averageSpeedKmh: toAnalyticsDoubleOrNull(json['averageSpeedKmh']),
      totalEnergyKwh: toAnalyticsDoubleOrNull(json['totalEnergyKwh']),
      efficiencyKwhPer100Km: toAnalyticsDoubleOrNull(
        json['efficiencyKwhPer100Km'],
      ),
    );
  }

  @override
  List<Object?> get props => [
    totalDistanceKm,
    tripCount,
    totalDrivingTimeSeconds,
    averageSpeedKmh,
    totalEnergyKwh,
    efficiencyKwhPer100Km,
  ];
}

/// Single point on the driving & energy trend series.
class TrendPoint extends Equatable {
  const TrendPoint({
    required this.date,
    this.energyKwh,
    this.distanceKm,
    this.tripIds = const [],
  });

  final DateTime date;
  final double? energyKwh;
  final double? distanceKm;
  final List<String> tripIds;

  factory TrendPoint.fromJson(Map<String, dynamic> json) {
    final date = parseAnalyticsDateRequired(
      json['date'],
      'trend.points[].date',
    );
    final rawTripIds = json['tripIds'];
    final tripIds = rawTripIds is List
        ? rawTripIds.whereType<String>().toList(growable: false)
        : const <String>[];

    return TrendPoint(
      date: date,
      energyKwh: toAnalyticsDoubleOrNull(json['energyKwh']),
      distanceKm: toAnalyticsDoubleOrNull(json['distanceKm']),
      tripIds: tripIds,
    );
  }

  @override
  List<Object?> get props => [date, energyKwh, distanceKm, tripIds];
}

/// Trend container holding bucket granularity and ordered points.
class AnalyticsTrend extends Equatable {
  const AnalyticsTrend({required this.granularity, required this.points});

  const AnalyticsTrend.empty()
    : granularity = Granularity.unknown,
      points = const [];

  final Granularity granularity;
  final List<TrendPoint> points;

  factory AnalyticsTrend.fromJson(Map<String, dynamic> json) {
    final granularity = Granularity.fromApi(json['granularity']);
    final rawPoints = json['points'];
    final points = <TrendPoint>[];
    if (rawPoints is List) {
      for (final item in rawPoints) {
        if (item is Map<String, dynamic>) {
          points.add(TrendPoint.fromJson(item));
        }
      }
    }
    return AnalyticsTrend(granularity: granularity, points: points);
  }

  @override
  List<Object?> get props => [granularity, points];
}

/// Top-level response model for `GET /vehicles/{id}/analytics/summary`.
class AnalyticsSummary extends Equatable {
  const AnalyticsSummary({
    required this.period,
    required this.metrics,
    required this.trend,
  });

  final AnalyticsPeriod period;
  final AnalyticsSummaryMetrics metrics;
  final AnalyticsTrend trend;

  bool get isEmpty => metrics.tripCount == 0;

  factory AnalyticsSummary.fromJson(Map<String, dynamic> json) {
    final rawPeriod = json['period'];
    if (rawPeriod is! Map<String, dynamic>) {
      throw const FormatException('Missing or invalid period');
    }
    final rawSummary = json['summary'];
    if (rawSummary is! Map<String, dynamic>) {
      throw const FormatException('Missing or invalid summary');
    }

    final rawTrend = json['trend'];
    final trend = rawTrend is Map<String, dynamic>
        ? AnalyticsTrend.fromJson(rawTrend)
        : const AnalyticsTrend.empty();

    return AnalyticsSummary(
      period: AnalyticsPeriod.fromJson(rawPeriod),
      metrics: AnalyticsSummaryMetrics.fromJson(rawSummary),
      trend: trend,
    );
  }

  @override
  List<Object?> get props => [period, metrics, trend];
}
