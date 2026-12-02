import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/unit_formatter.dart';
import '../../../trips/domain/route_utils.dart';
import '../../domain/analytics_summary.dart';
import '../analytics_view_model.dart';
import 'analytics_trend_bar_chart.dart';
import 'analytics_trend_table.dart';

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
    final colors = Theme.of(context).colorScheme;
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

    final selectedPoint =
        (_selectedIndex != null &&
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
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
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
                  setState(() => _metric = selection.first);
                },
              ),
              TextButton.icon(
                key: const Key('analytics_view_table_toggle'),
                onPressed: () => setState(() => _showTable = !_showTable),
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
            AnalyticsTrendDataTable(
              pointVms: pointVms,
              onSelectIndex: (index) => setState(() => _selectedIndex = index),
            )
          else
            Semantics(
              label: semanticsSummary,
              child: SizedBox(
                height: 240,
                child: AnalyticsTrendBarChart(
                  pointVms: pointVms,
                  metric: _metric,
                  formatter: formatter,
                  selectedIndex: _selectedIndex,
                  onSelectIndex: (index) =>
                      setState(() => _selectedIndex = index),
                ),
              ),
            ),
          if (selectedPoint != null) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            AnalyticsSelectedPointPanel(
              vm: selectedPoint,
              onViewSingleTrip: widget.onViewSingleTrip,
              onViewDayTrips: widget.onViewDayTrips,
            ),
          ],
        ],
      ),
    );
  }
}
