import 'package:material_ui/material_ui.dart';

import '../../../vehicles/domain/vehicle_status.dart';

/// Horizontal filter chip bar for [ChargingSessionsPage].
class ChargingSessionsFilterBar extends StatelessWidget {
  const ChargingSessionsFilterBar({
    super.key,
    required this.currentFilter,
    required this.onFilterSelected,
  });

  final ChargingState? currentFilter;
  final ValueChanged<ChargingState?> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    const options = <(String, String, ChargingState?)>[
      ('filter_all', 'All', null),
      ('filter_completed', 'Completed', ChargingState.completed),
      ('filter_interrupted', 'Interrupted', ChargingState.interrupted),
      ('filter_charging', 'Charging', ChargingState.charging),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            FilterChip(
              key: Key(options[i].$1),
              label: Text(options[i].$2),
              selected: currentFilter == options[i].$3,
              onSelected: (_) => onFilterSelected(options[i].$3),
            ),
          ],
        ],
      ),
    );
  }
}
