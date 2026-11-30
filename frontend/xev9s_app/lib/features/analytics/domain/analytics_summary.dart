import 'package:equatable/equatable.dart';

/// Aggregation period types supported by the analytics summary endpoint.
enum AnalyticsPeriodType {
  day,
  week,
  month,
  custom;

  /// Wire value sent to the backend API (uppercase `DAY|WEEK|MONTH|CUSTOM`).
  String toApi() => name.toUpperCase();

  /// Case-insensitive parser. Throws [FormatException] when unrecognized.
  static AnalyticsPeriodType fromApi(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid period.type');
    }
    switch (value.trim().toLowerCase()) {
      case 'day':
        return AnalyticsPeriodType.day;
      case 'week':
        return AnalyticsPeriodType.week;
      case 'month':
        return AnalyticsPeriodType.month;
      case 'custom':
        return AnalyticsPeriodType.custom;
      default:
        throw FormatException('Unknown period.type: $value');
    }
  }
}

/// Time-series bucket granularity for analytics trend points.
enum Granularity {
  hour,
  day,
  week,
  unknown;

  static Granularity fromApi(Object? value) {
    if (value is! String) return Granularity.unknown;
    switch (value.trim().toLowerCase()) {
      case 'hour':
        return Granularity.hour;
      case 'day':
        return Granularity.day;
      case 'week':
        return Granularity.week;
      default:
        return Granularity.unknown;
    }
  }
}

/// Effective date window returned in [AnalyticsSummary.period].
class AnalyticsPeriod extends Equatable {
  const AnalyticsPeriod({
    required this.type,
    required this.from,
    required this.to,
  });

  final AnalyticsPeriodType type;
  final DateTime from;
  final DateTime to;

  factory AnalyticsPeriod.fromJson(Map<String, dynamic> json) {
    final type = AnalyticsPeriodType.fromApi(json['type']);
    final from = _parseDateRequired(json['from'], 'period.from');
    final to = _parseDateRequired(json['to'], 'period.to');
    return AnalyticsPeriod(type: type, from: from, to: to);
  }

  @override
  List<Object?> get props => [type, from, to];
}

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
    final rawTripCount = json['trip_count'] ?? json['tripCount'];
    if (rawTripCount is! num) {
      throw const FormatException('Missing or invalid summary.trip_count');
    }
    final tripCount = rawTripCount.toInt();
    if (tripCount < 0) {
      throw FormatException('Invalid negative trip_count: $tripCount');
    }

    return AnalyticsSummaryMetrics(
      totalDistanceKm: _toDoubleOrNull(
        json['total_distance_km'] ?? json['totalDistanceKm'],
      ),
      tripCount: tripCount,
      totalDrivingTimeSeconds: _toIntOrNull(
        json['total_driving_time_seconds'] ?? json['totalDrivingTimeSeconds'],
      ),
      averageSpeedKmh: _toDoubleOrNull(
        json['average_speed_kmh'] ?? json['averageSpeedKmh'],
      ),
      totalEnergyKwh: _toDoubleOrNull(
        json['total_energy_kwh'] ?? json['totalEnergyKwh'],
      ),
      efficiencyKwhPer100Km: _toDoubleOrNull(
        json['efficiency_kwh_per_100km'] ?? json['efficiencyKwhPer100Km'],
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
    final date = _parseDateRequired(json['date'], 'trend.points[].date');
    final rawTripIds = json['trip_ids'] ?? json['tripIds'];
    final tripIds = rawTripIds is List
        ? rawTripIds.whereType<String>().toList(growable: false)
        : const <String>[];

    return TrendPoint(
      date: date,
      energyKwh: _toDoubleOrNull(json['energy_kwh'] ?? json['energyKwh']),
      distanceKm: _toDoubleOrNull(json['distance_km'] ?? json['distanceKm']),
      tripIds: tripIds,
    );
  }

  @override
  List<Object?> get props => [date, energyKwh, distanceKm, tripIds];
}

/// Trend container holding bucket granularity and ordered points.
class AnalyticsTrend extends Equatable {
  const AnalyticsTrend({
    required this.granularity,
    required this.points,
  });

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

/// Query specification for requesting an analytics summary.
class AnalyticsQuery extends Equatable {
  const AnalyticsQuery._({
    required this.period,
    this.from,
    this.to,
  });

  const AnalyticsQuery.preset(this.period)
      : from = null,
        to = null;

  AnalyticsQuery.custom({
    required DateTime from,
    required DateTime to,
  }) : this._(
          period: AnalyticsPeriodType.custom,
          from: _stripTime(from),
          to: _stripTime(to),
        );

  final AnalyticsPeriodType period;
  final DateTime? from;
  final DateTime? to;

  /// Builds query parameters: presets send ONLY `period`; custom sends
  /// `period=custom`, `from=yyyy-MM-dd`, and `to=yyyy-MM-dd` from local calendar.
  Map<String, dynamic> toQueryParameters() {
    if (period != AnalyticsPeriodType.custom) {
      return {'period': period.toApi()};
    }
    return {
      'period': period.toApi(),
      if (from != null) 'from': formatLocalDateIso(from!),
      if (to != null) 'to': formatLocalDateIso(to!),
    };
  }

  @override
  List<Object?> get props => [period, from, to];
}

/// Formats a [DateTime] as `yyyy-MM-dd` using its local calendar fields.
String formatLocalDateIso(DateTime date) {
  final local = date.isUtc ? date.toLocal() : date;
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime _stripTime(DateTime date) {
  final local = date.isUtc ? date.toLocal() : date;
  return DateTime(local.year, local.month, local.day);
}

DateTime _parseDateRequired(Object? value, String fieldName) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing or invalid $fieldName');
  }
  final parsed = DateTime.tryParse(value.trim());
  if (parsed == null) {
    throw FormatException('Invalid date format for $fieldName: $value');
  }
  return parsed;
}

double? _toDoubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return null;
}

int? _toIntOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return null;
}
