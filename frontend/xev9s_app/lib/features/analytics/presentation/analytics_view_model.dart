import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/unit_formatter.dart';
import '../domain/analytics_summary.dart';
import 'analytics_trend_view_models.dart';

export 'analytics_trend_view_models.dart';

/// Pure Dart view-model helpers for [AnalyticsSummary] presentation.
class AnalyticsViewModel {
  AnalyticsViewModel._();

  static const String unavailableLabel = 'Unavailable';

  /// Formats the effective response period as e.g. `"10 Nov - 16 Nov"`.
  static String formatPeriodSubtitle(AnalyticsPeriod period) {
    final fromLocal = period.from.isUtc ? period.from.toLocal() : period.from;
    final toLocal = period.to.isUtc ? period.to.toLocal() : period.to;
    final fmt = fromLocal.year == toLocal.year
        ? DateFormat('d MMM')
        : DateFormat('d MMM yyyy');
    return '${fmt.format(fromLocal)} - ${fmt.format(toLocal)}';
  }

  /// Formats efficiency in the active distance unit, returning `"Unavailable"` when null.
  static String formatEfficiency(
    double? value, {
    UnitFormatter formatter = const UnitFormatter(),
  }) {
    if (value == null) return unavailableLabel;
    return formatter.formatEfficiency(value);
  }

  /// Builds the 6 summary cards with explicit units and `"Unavailable"` for nulls.
  static List<AnalyticsCardItem> buildSummaryCards(
    AnalyticsSummaryMetrics metrics, {
    UnitFormatter formatter = const UnitFormatter(),
  }) {
    AnalyticsCardItem card(
      String id,
      String title,
      num? value,
      String Function() format,
    ) => AnalyticsCardItem(
      id: id,
      title: title,
      valueText: value == null ? unavailableLabel : format(),
    );

    return [
      card(
        'total_distance',
        'Total distance',
        metrics.totalDistanceKm,
        () => formatter.formatDistance(metrics.totalDistanceKm),
      ),
      AnalyticsCardItem(
        id: 'trip_count',
        title: 'Trips',
        valueText: metrics.tripCount.toString(),
      ),
      card(
        'driving_time',
        'Driving time',
        metrics.totalDrivingTimeSeconds,
        () => Formatters.formatDuration(metrics.totalDrivingTimeSeconds),
      ),
      card(
        'average_speed',
        'Average speed',
        metrics.averageSpeedKmh,
        () => formatter.formatSpeed(metrics.averageSpeedKmh),
      ),
      card(
        'energy_used',
        'Energy used',
        metrics.totalEnergyKwh,
        () => Formatters.formatKwh(metrics.totalEnergyKwh),
      ),
      card(
        'efficiency',
        'Efficiency',
        metrics.efficiencyKwhPer100Km,
        () => formatEfficiency(
          metrics.efficiencyKwhPer100Km,
          formatter: formatter,
        ),
      ),
    ];
  }

  /// Caps trend points to [maxPoints] by retaining the latest N points.
  static List<TrendPoint> capVisiblePoints(
    List<TrendPoint> points, {
    int maxPoints = AppConstants.chartMaxVisiblePoints,
  }) {
    if (maxPoints <= 0) return const [];
    if (points.length <= maxPoints) return points;
    return points.sublist(points.length - maxPoints);
  }

  /// Formats x-axis label based on [granularity].
  static String formatAxisLabel(DateTime date, Granularity granularity) {
    final local = date.isUtc ? date.toLocal() : date;
    return switch (granularity) {
      Granularity.hour => DateFormat('HH:mm').format(local),
      Granularity.day => DateFormat('d MMM').format(local),
      Granularity.week => 'Week of ${DateFormat('d MMM').format(local)}',
      Granularity.unknown => DateFormat('d MMM').format(local),
    };
  }

  /// Builds chart & table point view-models for [trend] and [metric].
  static List<AnalyticsTrendPointVm> buildTrendPoints(
    AnalyticsTrend trend,
    AnalyticsMetricToggle metric, {
    int maxPoints = AppConstants.chartMaxVisiblePoints,
    UnitFormatter formatter = const UnitFormatter(),
  }) {
    final visible = capVisiblePoints(trend.points, maxPoints: maxPoints);
    return visible
        .map((point) {
          final axisLabel = formatAxisLabel(point.date, trend.granularity);
          final local = point.date.isUtc ? point.date.toLocal() : point.date;
          final fullDateLabel = trend.granularity == Granularity.hour
              ? DateFormat('d MMM, HH:mm').format(local)
              : DateFormat('d MMM yyyy').format(local);
          final energyLabel = Formatters.formatKwh(point.energyKwh);
          final distanceLabel = formatter.formatDistance(point.distanceKm);
          final metricValue = switch (metric) {
            AnalyticsMetricToggle.energy => point.energyKwh,
            AnalyticsMetricToggle.distance => formatter.convertDistance(
              point.distanceKm,
            ),
          };
          final valuePart = metricValue == null
              ? 'No data'
              : (metric == AnalyticsMetricToggle.energy
                    ? Formatters.formatKwh(metricValue)
                    : distanceLabel);

          return AnalyticsTrendPointVm(
            point: point,
            axisLabel: axisLabel,
            fullDateLabel: fullDateLabel,
            energyLabel: energyLabel,
            distanceLabel: distanceLabel,
            metricValue: metricValue,
            tooltipText: '$axisLabel\n$valuePart',
          );
        })
        .toList(growable: false);
  }

  /// Builds an accessible Semantics summary for the chart, e.g.
  /// `"Energy by day, highest 5.2 kWh on 12 Nov"`.
  static String buildChartSemanticsSummary(
    AnalyticsTrend trend,
    AnalyticsMetricToggle metric, {
    UnitFormatter formatter = const UnitFormatter(),
  }) => formatAnalyticsChartSemanticsSummary(
    buildTrendPoints(trend, metric, formatter: formatter),
    trend.granularity,
    metric,
  );

  /// Builds the selected point panel view-model.
  static SelectedTrendPointVm buildSelectedPoint(
    TrendPoint point,
    Granularity granularity, {
    UnitFormatter formatter = const UnitFormatter(),
  }) {
    final local = point.date.isUtc ? point.date.toLocal() : point.date;
    final dateLabel = granularity == Granularity.hour
        ? DateFormat('d MMM yyyy, HH:mm').format(local)
        : DateFormat('d MMM yyyy').format(local);
    return SelectedTrendPointVm(
      dateLabel: dateLabel,
      energyLabel: point.energyKwh == null
          ? unavailableLabel
          : Formatters.formatKwh(point.energyKwh),
      distanceLabel: point.distanceKm == null
          ? unavailableLabel
          : formatter.formatDistance(point.distanceKm),
      tripIds: point.tripIds,
      pointDate: local,
    );
  }
}
