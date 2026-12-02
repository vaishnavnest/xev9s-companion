import 'package:material_ui/material_ui.dart';

import '../../../trips/domain/route_utils.dart';
import '../analytics_view_model.dart';

/// Accessible tabular view of [AnalyticsTrendPointVm] entries.
class AnalyticsTrendDataTable extends StatelessWidget {
  const AnalyticsTrendDataTable({
    super.key,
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

/// Detail panel displayed below the trend chart/table when a data point is
/// selected, offering navigation to the underlying trip(s).
class AnalyticsSelectedPointPanel extends StatelessWidget {
  const AnalyticsSelectedPointPanel({
    super.key,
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
