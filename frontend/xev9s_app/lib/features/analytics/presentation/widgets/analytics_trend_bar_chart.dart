import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/unit_formatter.dart';
import '../analytics_view_model.dart';

/// Interactive bar chart rendering daily or per-trip driving/energy trends.
class AnalyticsTrendBarChart extends StatelessWidget {
  const AnalyticsTrendBarChart({
    super.key,
    required this.pointVms,
    required this.metric,
    required this.formatter,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final List<AnalyticsTrendPointVm> pointVms;
  final AnalyticsMetricToggle metric;
  final UnitFormatter formatter;
  final int? selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (pointVms.isEmpty) {
      return Center(
        child: Text(
          'No trend points available',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    var maxY = 0.0;
    for (final vm in pointVms) {
      final v = vm.metricValue;
      if (v != null && v > maxY) {
        maxY = v;
      }
    }
    final chartMaxY = maxY <= 0 ? 10.0 : (maxY * 1.2);
    final labelStep = pointVms.length > 10 ? (pointVms.length / 6).ceil() : 1;

    return BarChart(
      key: const Key('analytics_bar_chart'),
      BarChartData(
        maxY: chartMaxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colors.outlineVariant.withValues(alpha: 0.25),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            tooltipBorderRadius: BorderRadius.circular(12),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 3,
            ),
            tooltipMargin: 6,
            getTooltipColor: (_) =>
                colors.primaryContainer.withValues(alpha: 0.85),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (groupIndex < 0 || groupIndex >= pointVms.length) return null;
              final vm = pointVms[groupIndex];
              final label = vm.metricValue == null
                  ? 'No data'
                  : vm.metricValue!.toStringAsFixed(
                      vm.metricValue! < 1 ? 2 : 1,
                    );
              return BarTooltipItem(
                label,
                TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              );
            },
          ),
          touchCallback: (event, response) {
            if (!event.isInterestedForInteractions) return;
            final spot = response?.spot;
            if (spot != null && event is FlTapUpEvent) {
              onSelectIndex(spot.touchedBarGroupIndex);
            }
          },
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: Text(
              metric.unitFor(formatter),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (value, meta) {
                if (value == meta.max) return const SizedBox.shrink();
                return Text(
                  value.toStringAsFixed(value >= 10 ? 0 : 1),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= pointVms.length) {
                  return const SizedBox.shrink();
                }
                if (idx % labelStep != 0 && idx != pointVms.length - 1) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    pointVms[idx].axisLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: List.generate(pointVms.length, (index) {
          final vm = pointVms[index];
          final value = vm.metricValue;
          final isSelected = selectedIndex == index;
          // Null metric values are drawn as NO bar (never 0).
          return BarChartGroupData(
            x: index,
            showingTooltipIndicators: value != null ? const [0] : const [],
            barRods: value == null
                ? const []
                : [
                    BarChartRodData(
                      toY: value,
                      width: pointVms.length > 20 ? 10 : 20,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(6),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: isSelected
                            ? [colors.secondary, colors.primary]
                            : [colors.primaryContainer, colors.primary],
                      ),
                    ),
                  ],
          );
        }),
      ),
    );
  }
}
