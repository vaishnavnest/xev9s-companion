import 'package:material_ui/material_ui.dart';

import '../../domain/control_availability.dart';

class FobHintsSection extends StatelessWidget {
  const FobHintsSection({super.key, required this.availability});

  final ControlAvailability availability;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (availability.lockDisabledReason != null) ...[
          const SizedBox(height: 12),
          Text(
            availability.lockDisabledReason!,
            key: const Key('lock-disabled-reason'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (availability.climateDisabledReason != null &&
            availability.climateDisabledReason !=
                availability.lockDisabledReason) ...[
          const SizedBox(height: 6),
          Text(
            availability.climateDisabledReason!,
            key: const Key('climate-disabled-reason'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (availability.drivingHint != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.directions_car,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    availability.drivingHint!,
                    key: const Key('driving-hint-text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
