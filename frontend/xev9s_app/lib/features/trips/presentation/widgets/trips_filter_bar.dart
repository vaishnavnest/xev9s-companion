import 'package:material_ui/material_ui.dart';

import '../../domain/route_utils.dart';
import '../../domain/trip_status.dart';

/// Horizontal scrollable filter bar for trip status and date range presets.
class TripsFilterBar extends StatelessWidget {
  const TripsFilterBar({
    super.key,
    required this.statusFilter,
    required this.dateRange,
    required this.hasActiveFilters,
    required this.onStatusSelected,
    required this.onDatePresetSelected,
    required this.onClearFilters,
  });

  final TripStatus? statusFilter;
  final TripDateRange? dateRange;
  final bool hasActiveFilters;
  final ValueChanged<TripStatus?> onStatusSelected;
  final ValueChanged<TripDatePreset?> onDatePresetSelected;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          ChoiceChip(
            key: const Key('trip_filter_status_all'),
            label: const Text('All'),
            selected: statusFilter == null,
            onSelected: (_) => onStatusSelected(null),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            key: const Key('trip_filter_status_completed'),
            label: const Text('Completed'),
            selected: statusFilter == TripStatus.completed,
            onSelected: (selected) =>
                onStatusSelected(selected ? TripStatus.completed : null),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            key: const Key('trip_filter_status_ongoing'),
            label: const Text('Ongoing'),
            selected: statusFilter == TripStatus.ongoing,
            onSelected: (selected) =>
                onStatusSelected(selected ? TripStatus.ongoing : null),
          ),
          const SizedBox(width: 16),
          ChoiceChip(
            key: const Key('trip_filter_date_today'),
            label: const Text('Today'),
            selected: dateRange?.preset == TripDatePreset.today,
            onSelected: (selected) =>
                onDatePresetSelected(selected ? TripDatePreset.today : null),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            key: const Key('trip_filter_date_7d'),
            label: const Text('7 days'),
            selected: dateRange?.preset == TripDatePreset.last7Days,
            onSelected: (selected) => onDatePresetSelected(
              selected ? TripDatePreset.last7Days : null,
            ),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            key: const Key('trip_filter_date_30d'),
            label: const Text('30 days'),
            selected: dateRange?.preset == TripDatePreset.last30Days,
            onSelected: (selected) => onDatePresetSelected(
              selected ? TripDatePreset.last30Days : null,
            ),
          ),
          const SizedBox(width: 8),
          ActionChip(
            key: const Key('trip_filter_date_custom'),
            avatar: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(
              dateRange?.preset == TripDatePreset.custom
                  ? 'Custom (Active)'
                  : 'Custom...',
            ),
            onPressed: () => onDatePresetSelected(TripDatePreset.custom),
          ),
          if (hasActiveFilters) ...[
            const SizedBox(width: 12),
            TextButton.icon(
              key: const Key('trip_filter_clear'),
              onPressed: onClearFilters,
              icon: const Icon(Icons.clear_rounded, size: 18),
              label: const Text('Clear filters'),
            ),
          ],
        ],
      ),
    );
  }
}
