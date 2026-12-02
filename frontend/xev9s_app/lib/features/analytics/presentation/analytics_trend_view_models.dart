import 'package:equatable/equatable.dart';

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

/// Builds an accessible Semantics summary for the chart, e.g.
/// `"Energy by day, highest 5.2 kWh on 12 Nov"`.
String formatAnalyticsChartSemanticsSummary(
  List<AnalyticsTrendPointVm> vms,
  Granularity granularity,
  AnalyticsMetricToggle metric,
) {
  final metricName = metric == AnalyticsMetricToggle.energy
      ? 'Energy'
      : 'Distance';
  final granName = switch (granularity) {
    Granularity.hour => 'hour',
    Granularity.day => 'day',
    Granularity.week => 'week',
    Granularity.unknown => 'period',
  };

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
