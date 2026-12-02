import 'package:material_ui/material_ui.dart';

import '../../../notifications/domain/notification_enums.dart';
import '../../domain/preferences.dart';
import '../profile_view_model.dart';
import 'profile_preferences_summary_tiles.dart';
import 'profile_section_widgets.dart';

class ProfilePreferencesCard extends StatelessWidget {
  const ProfilePreferencesCard({
    super.key,
    required this.units,
    required this.notifications,
    required this.onOpenPreferences,
  });

  final UnitPreferences units;
  final NotificationPreferences notifications;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLowBatteryOn = notifications.enabledTypes.contains(
      NotificationType.lowBattery,
    );
    final totalTypes = NotificationPreferences.allTypes.length;
    final enabledCount = notifications.enabledTypes
        .where((t) => t != NotificationType.unknown)
        .length;

    return Card(
      key: const Key('profile_preferences_card'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileSectionHeader(
              title: 'Preferences',
              trailing: ProfilePillBadge(
                label: 'SYNCHRONIZED',
                backgroundColor: colors.primaryContainer.withValues(
                  alpha: 0.45,
                ),
                foregroundColor: colors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ProfileUnitMiniTile(
                    key: const Key('profile_pref_distance_summary'),
                    badgeText: units.distance.shortLabel.toUpperCase(),
                    label: 'Distance',
                    value: units.distance.shortLabel,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ProfileUnitMiniTile(
                    key: const Key('profile_pref_temp_summary'),
                    badgeText: units.temperature.shortLabel,
                    label: 'Temp',
                    value: units.temperature.shortLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ProfilePrefSummaryRow(
              key: const Key('profile_pref_battery_summary'),
              icon: Icons.bolt_rounded,
              iconColor: colors.tertiary,
              title: ProfileViewModel.lowBatterySummary(notifications),
              subtitle: isLowBatteryOn
                  ? 'Push notification enabled'
                  : 'Low battery alert muted',
              trailing: ProfilePillBadge(
                label: isLowBatteryOn ? 'Active' : 'Off',
                backgroundColor: isLowBatteryOn
                    ? colors.primaryContainer.withValues(alpha: 0.45)
                    : colors.surfaceContainerHighest,
                foregroundColor: isLowBatteryOn
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            ProfilePrefSummaryRow(
              key: const Key('profile_pref_alerts_summary'),
              icon: Icons.notifications_none_rounded,
              iconColor: colors.primary,
              title: ProfileViewModel.alertsSummary(notifications),
              trailing: Text(
                enabledCount == totalTypes ? 'All armed' : 'Custom',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('profile_preferences_btn'),
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: onOpenPreferences,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Preferences  ›'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
