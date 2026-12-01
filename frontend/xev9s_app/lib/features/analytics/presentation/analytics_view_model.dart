import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/unit_formatter.dart';
import '../domain/analytics_summary.dart';

/// Metric displayed on the analytics trend chart.
enum AnalyticsMetricToggle {
  energy,
  distance;

  String labelFor(UnitFormatter formatter) => switch (this) {
        AnalyticsMetricToggle.energy => 'Energy (kWh)',
        AnalyticsMetricToggle.distance =>
          'Distance (${formatter.distanceUnitLabel})',
      };

  String unitFor(UnitFormatter formatter) => switch (this) {
        AnalyticsMetricToggle.energy => 'kWh',
        AnalyticsMetricToggle.distance => formatter.distanceUnitLabel,
      };
}

/// Pure view-model for a single summary metric card.
class AnalyticsCardItem extends Equatable {
  const AnalyticsCardItem({
    required this.id,
    required this.title,
    required this.valueText,
  });

  final String id;
  final String title;
  final String valueText;

  @override
  List<Object?> get props => [id, title, valueText];
}

/// Pure view-model for one bar/row in the trend chart and accessible table.
class AnalyticsTrendPointVm extends Equatable {
  const AnalyticsTrendPointVm({
    required this.point,
    required this.axisLabel,
    required this.fullDateLabel,
    required this.energyLabel,
    required this.distanceLabel,
    required this.metricValue,
    required this.tooltipText,
  });

  final TrendPoint point;
  final String axisLabel;
  final String fullDateLabel;
  final String energyLabel;
  final String distanceLabel;

  /// Numeric value for the active [AnalyticsMetricToggle], or `null` when
  /// unavailable (rendered as NO bar, never 0).
  final double? metricValue;

  final String tooltipText;

  @override
  List<Object?> get props => [
        point,
        axisLabel,
        fullDateLabel,
        energyLabel,
        distanceLabel,
        metricValue,
        tooltipText,
      ];
}

/// Pure view-model for the selected chart point's trip drill-down panel.
class SelectedTrendPointVm extends Equatable {
  const SelectedTrendPointVm({
    required this.dateLabel,
    required this.energyLabel,
    required this.distanceLabel,
    required this.tripIds,
    required this.pointDate,
  });

  final String dateLabel;
  final String energyLabel;
  final String distanceLabel;
  final List<String> tripIds;
  final DateTime pointDate;

  String get tripsActionLabel {
    if (tripIds.isEmpty) return 'No trips';
    if (tripIds.length == 1) return 'View trip';
    return 'View ${tripIds.length} trips';
  }

  @override
  List<Object?> get props => [
        dateLabel,
        energyLabel,
        distanceLabel,
        tripIds,
        pointDate,
      ];
}

/// Pure Dart view-model helpers for [AnalyticsSummary] presentation.
class AnalyticsViewModel {
  AnalyticsViewModel._();

  static const String unavailableLabel = 'Unavailable';

  /// Formats the effective response period as e.g. `"10 Nov - 16 Nov"`.
  static String formatPeriodSubtitle(AnalyticsPeriod period) {
    final fromLocal = period.from.isUtc ? period.from.toLocal() : period.from;
    final toLocal = period.to.isUtc ? period.to.toLocal() : period.to;
    if (fromLocal.year == toLocal.year) {
      final fmt = DateFormat('d MMM');
      return '${fmt.format(fromLocal)} - ${fmt.format(toLocal)}';
    }
    final fmt = DateFormat('d MMM yyyy');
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
    return [
      AnalyticsCardItem(
        id: 'total_distance',
        title: 'Total distance',
        valueText: metrics.totalDistanceKm == null
            ? unavailableLabel
            : formatter.formatDistance(metrics.totalDistanceKm),
      ),
      AnalyticsCardItem(
        id: 'trip_count',
        title: 'Trips',
        valueText: metrics.tripCount.toString(),
      ),
      AnalyticsCardItem(
        id: 'driving_time',
        title: 'Driving time',
        valueText: metrics.totalDrivingTimeSeconds == null
            ? unavailableLabel
            : Formatters.formatDuration(metrics.totalDrivingTimeSeconds),
      ),
      AnalyticsCardItem(
        id: 'average_speed',
        title: 'Average speed',
        valueText: metrics.averageSpeedKmh == null
            ? unavailableLabel
            : formatter.formatSpeed(metrics.averageSpeedKmh),
      ),
      AnalyticsCardItem(
        id: 'energy_used',
        title: 'Energy used',
        valueText: metrics.totalEnergyKwh == null
            ? unavailableLabel
            : Formatters.formatKwh(metrics.totalEnergyKwh),
      ),
      AnalyticsCardItem(
        id: 'efficiency',
        title: 'Efficiency',
        valueText: formatEfficiency(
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
    return visible.map((point) {
      final axisLabel = formatAxisLabel(point.date, trend.granularity);
      final local = point.date.isUtc ? point.date.toLocal() : point.date;
      final fullDateLabel = trend.granularity == Granularity.hour
          ? DateFormat('d MMM, HH:mm').format(local)
          : DateFormat('d MMM yyyy').format(local);
      final energyLabel = Formatters.formatKwh(point.energyKwh);
      final distanceLabel = formatter.formatDistance(point.distanceKm);
      final metricValue = switch (metric) {
        AnalyticsMetricToggle.energy => point.energyKwh,
        AnalyticsMetricToggle.distance =>
          formatter.convertDistance(point.distanceKm),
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
    }).toList(growable: false);
  }

  /// Builds an accessible Semantics summary for the chart, e.g.
  /// `"Energy by day, highest 5.2 kWh on 12 Nov"`.
  static String buildChartSemanticsSummary(
    AnalyticsTrend trend,
    AnalyticsMetricToggle metric, {
    UnitFormatter formatter = const UnitFormatter(),
  }) {
    final metricName =
        metric == AnalyticsMetricToggle.energy ? 'Energy' : 'Distance';
    final granName = switch (trend.granularity) {
      Granularity.hour => 'hour',
      Granularity.day => 'day',
      Granularity.week => 'week',
      Granularity.unknown => 'period',
    };

    final vms = buildTrendPoints(trend, metric, formatter: formatter);
    AnalyticsTrendPointVm? highest;
    for (final vm in vms) {
      final val = vm.metricValue;
      if (val != null && (highest == null || val > highest.metricValue!)) {
        highest = vm;
      }
    }

    if (highest == null) {
      return '$metricName by $granName, no data available';
    }
    final formattedHighest = metric == AnalyticsMetricToggle.energy
        ? highest.energyLabel
        : highest.distanceLabel;
    return '$metricName by $granName, highest $formattedHighest on ${highest.axisLabel}';
  }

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
