import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';

class LowBatteryAlertCard extends StatelessWidget {
  const LowBatteryAlertCard({
    super.key,
    required this.isLowBatteryOn,
    required this.thresholdPercent,
    required this.onChanged,
  });

  final bool isLowBatteryOn;
  final int thresholdPercent;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.battery_charging_full_rounded,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Low-battery alert',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Notifies you when battery range drops below this level',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isLowBatteryOn
                        ? colors.primary
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$thresholdPercent%',
                    key: const Key('prefs_low_battery_value'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isLowBatteryOn
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Slider(
              key: const Key('prefs_low_battery_slider'),
              min: AppConstants.lowBatteryThresholdMin.toDouble(),
              max: AppConstants.lowBatteryThresholdMax.toDouble(),
              divisions:
                  (AppConstants.lowBatteryThresholdMax -
                      AppConstants.lowBatteryThresholdMin) ~/
                  AppConstants.lowBatteryThresholdStep,
              value: thresholdPercent.toDouble(),
              label: '$thresholdPercent%',
              onChanged: isLowBatteryOn
                  ? (val) => onChanged(val.round())
                  : null,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${AppConstants.lowBatteryThresholdMin}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${AppConstants.lowBatteryThresholdDefault}% REC',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${AppConstants.lowBatteryThresholdMax}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (!isLowBatteryOn) ...[
              const SizedBox(height: 8),
              Text(
                'Enable Low battery alerts below to adjust the threshold.',
                key: const Key('prefs_low_battery_disabled_note'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
