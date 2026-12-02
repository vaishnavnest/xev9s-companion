import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/utils/unit_formatter.dart';
import '../../../trips/domain/route_utils.dart';
import '../../domain/analytics_summary.dart';
import '../analytics_view_model.dart';

/// Interactive trend chart + accessible table toggle for Driving & Energy (UC-07).
class AnalyticsTrendChart extends ConsumerStatefulWidget {
  const AnalyticsTrendChart({
    super.key,
    required this.trend,
    required this.onViewSingleTrip,
    required this.onViewDayTrips,
  });

  final AnalyticsTrend trend;
  final ValueChanged<String> onViewSingleTrip;
  final ValueChanged<TripDateRange> onViewDayTrips;

  @override
  ConsumerState<AnalyticsTrendChart> createState() =>
      _AnalyticsTrendChartState();
}

class _AnalyticsTrendChartState extends ConsumerState<AnalyticsTrendChart> {
  AnalyticsMetricToggle _metric = AnalyticsMetricToggle.energy;
  bool _showTable = false;
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant AnalyticsTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trend != widget.trend) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final formatter = ref.watch(unitFormatterProvider);
    final pointVms = AnalyticsViewModel.buildTrendPoints(
      widget.trend,
      _metric,
      formatter: formatter,
    );
    final semanticsSummary = AnalyticsViewModel.buildChartSemanticsSummary(
      widget.trend,
      _metric,
      formatter: formatter,
    );

    final selectedPoint = (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < pointVms.length)
        ? AnalyticsViewModel.buildSelectedPoint(
            pointVms[_selectedIndex!].point,
            widget.trend.granularity,
            formatter: formatter,
          )
        : null;

    return Container(
      key: const Key('analytics_trend_card'),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.25),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              SegmentedButton<AnalyticsMetricToggle>(
                key: const Key('analytics_metric_toggle'),
                segments: [
                  ButtonSegment(
                    value: AnalyticsMetricToggle.energy,
                    label: Text(
                      AnalyticsMetricToggle.energy.labelFor(formatter),
                    ),
                  ),
                  ButtonSegment(
                    value: AnalyticsMetricToggle.distance,
                    label: Text(
                      AnalyticsMetricToggle.distance.labelFor(formatter),
                    ),
                  ),
                ],
                selected: {_metric},
                onSelectionChanged: (selection) {
                  setState(() {
                    _metric = selection.first;
                  });
                },
              ),
              TextButton.icon(
                key: const Key('analytics_view_table_toggle'),
                onPressed: () {
                  setState(() {
                    _showTable = !_showTable;
                  });
                },
                icon: Icon(
                  _showTable ? Icons.bar_chart : Icons.table_chart_outlined,
                  size: 18,
                ),
                label: Text(_showTable ? 'View as chart' : 'View as table'),
              ),
            ],
          ),
          const SizedBox(height: 20),
            if (_showTable)
              _TrendDataTable(
                pointVms: pointVms,
                onSelectIndex: (index) {
                  setState(() {
                    _selectedIndex = index;
                  });
                },
              )
            else
              Semantics(
                label: semanticsSummary,
                child: SizedBox(
                  height: 240,
                  child: _buildBarChart(
                    context,
                    pointVms,
                    colors,
                    theme,
                    formatter,
                  ),
                ),
              ),
            if (selectedPoint != null) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _SelectedPointPanel(
                vm: selectedPoint,
                onViewSingleTrip: widget.onViewSingleTrip,
                onViewDayTrips: widget.onViewDayTrips,
              ),
            ],
          ],
        ),
    );
  }

  Widget _buildBarChart(
    BuildContext context,
    List<AnalyticsTrendPointVm> pointVms,
    ColorScheme colors,
    ThemeData theme,
    UnitFormatter formatter,
  ) {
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
              setState(() {
                _selectedIndex = spot.touchedBarGroupIndex;
              });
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
              _metric.unitFor(formatter),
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
          final isSelected = _selectedIndex == index;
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
                            : [
                                colors.primaryContainer,
                                colors.primary,
                              ],
                      ),
                    ),
                  ],
          );
        }),
      ),
    );
  }
}

class _TrendDataTable extends StatelessWidget {
  const _TrendDataTable({
    required this.pointVms,
    required this.onSelectIndex,
  });

  final List<AnalyticsTrendPointVm> pointVms;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        key: const Key('analytics_trend_table'),
        columns: const [
          DataColumn(label: Text('Date')),
          DataColumn(label: Text('Energy'), numeric: true),
          DataColumn(label: Text('Distance'), numeric: true),
        ],
        rows: List.generate(pointVms.length, (index) {
          final vm = pointVms[index];
          return DataRow(
            onSelectChanged: (_) => onSelectIndex(index),
            cells: [
              DataCell(Text(vm.fullDateLabel)),
              DataCell(Text(vm.energyLabel)),
              DataCell(Text(vm.distanceLabel)),
            ],
          );
        }),
      ),
    );
  }
}

class _SelectedPointPanel extends StatelessWidget {
  const _SelectedPointPanel({
    required this.vm,
    required this.onViewSingleTrip,
    required this.onViewDayTrips,
  });

  final SelectedTrendPointVm vm;
  final ValueChanged<String> onViewSingleTrip;
  final ValueChanged<TripDateRange> onViewDayTrips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const Key('analytics_selected_point_panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vm.dateLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Energy: ${vm.energyLabel}  •  Distance: ${vm.distanceLabel}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (vm.tripIds.isEmpty)
            Text(
              'No trips',
              key: const Key('analytics_selected_no_trips'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else if (vm.tripIds.length == 1)
            FilledButton.tonalIcon(
              key: const Key('analytics_view_single_trip_btn'),
              onPressed: () => onViewSingleTrip(vm.tripIds.first),
              icon: const Icon(Icons.route),
              label: Text(vm.tripsActionLabel),
            )
          else
            FilledButton.tonalIcon(
              key: const Key('analytics_view_day_trips_btn'),
              onPressed: () {
                final day = DateTime(
                  vm.pointDate.year,
                  vm.pointDate.month,
                  vm.pointDate.day,
                );
                onViewDayTrips(TripDateRange.custom(day, day));
              },
              icon: const Icon(Icons.list_alt),
              label: Text(vm.tripsActionLabel),
            ),
        ],
      ),
    );
  }
}
