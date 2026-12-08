import 'package:material_ui/material_ui.dart';

import '../../domain/preferences.dart';
import '../profile_view_model.dart';

class UnitsPreferencesCard extends StatelessWidget {
  const UnitsPreferencesCard({
    super.key,
    required this.units,
    required this.onDistanceChanged,
  });

  final UnitPreferences units;
  final ValueChanged<DistanceUnit> onDistanceChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Units',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  units.distance == DistanceUnit.km
                      ? 'Metric preferred'
                      : 'Imperial preferred',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Distance', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<DistanceUnit>(
              key: const Key('prefs_distance_unit_selector'),
              segments: const [
                ButtonSegment(
                  value: DistanceUnit.km,
                  label: Text('Kilometres'),
                ),
                ButtonSegment(value: DistanceUnit.miles, label: Text('Miles')),
              ],
              selected: {units.distance},
              onSelectionChanged: (sel) => onDistanceChanged(sel.first),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                ProfileViewModel.distancePreviewLine(units.distance),
                key: const Key('prefs_units_preview'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
