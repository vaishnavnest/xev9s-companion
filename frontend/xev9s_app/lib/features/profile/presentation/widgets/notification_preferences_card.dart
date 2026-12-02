import 'package:material_ui/material_ui.dart';

import '../../../notifications/domain/notification_enums.dart';
import '../profile_view_model.dart';

class NotificationPreferencesCard extends StatelessWidget {
  const NotificationPreferencesCard({
    super.key,
    required this.enabledTypes,
    required this.onToggleAll,
    required this.onToggleType,
  });

  final Set<NotificationType> enabledTypes;
  final ValueChanged<bool> onToggleAll;
  final void Function(NotificationType type, bool enabled) onToggleType;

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
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Notifications',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: const Key('prefs_turn_all_on_btn'),
                      onPressed: () => onToggleAll(true),
                      child: const Text('Turn all on'),
                    ),
                    TextButton(
                      key: const Key('prefs_turn_all_off_btn'),
                      onPressed: () => onToggleAll(false),
                      child: const Text('Turn all off'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final (category, types)
                in ProfileViewModel.notificationGroups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      ProfileViewModel.groupTitle(category),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        ProfileViewModel.groupCountLabel(enabledTypes, types),
                        key: Key('prefs_group_count_${category.wireValue}'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (final type in types)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      key: Key('prefs_switch_${type.wireValue}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      title: Text(ProfileViewModel.notificationTypeLabel(type)),
                      value: enabledTypes.contains(type),
                      onChanged: (val) => onToggleType(type, val),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
