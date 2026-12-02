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
    final from = parseAnalyticsDateRequired(json['from'], 'period.from');
    final to = parseAnalyticsDateRequired(json['to'], 'period.to');
    return AnalyticsPeriod(type: type, from: from, to: to);
  }

  @override
  List<Object?> get props => [type, from, to];
}

/// Query specification for requesting an analytics summary.
class AnalyticsQuery extends Equatable {
  const AnalyticsQuery._({required this.period, this.from, this.to});

  const AnalyticsQuery.preset(this.period) : from = null, to = null;

  AnalyticsQuery.custom({required DateTime from, required DateTime to})
    : this._(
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

DateTime parseAnalyticsDateRequired(Object? value, String fieldName) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing or invalid $fieldName');
  }
  final parsed = DateTime.tryParse(value.trim());
  if (parsed == null) {
    throw FormatException('Invalid date format for $fieldName: $value');
  }
  return parsed;
}

double? toAnalyticsDoubleOrNull(Object? value) =>
    value is num ? value.toDouble() : null;

int? toAnalyticsIntOrNull(Object? value) => value is num ? value.toInt() : null;
