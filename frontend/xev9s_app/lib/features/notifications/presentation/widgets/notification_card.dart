import 'package:material_ui/material_ui.dart';

import '../../domain/app_notification.dart';
import '../../domain/notification_helpers.dart';
import '../notification_icons.dart';
import '../notifications_view_model.dart';
import 'notification_card_actions.dart';

class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.item,
    required this.vm,
    required this.selectionMode,
    required this.isSelected,
    required this.onTap,
    required this.onOpenDeepLink,
    required this.onToggleRead,
    required this.onDelete,
  });

  final AppNotification item;
  final NotificationItemViewModel vm;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onOpenDeepLink;
  final VoidCallback onToggleRead;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final severityColor = notificationSeverityColor(vm.severity, colorScheme);
    final textColor = vm.isQuieter
        ? colorScheme.onSurfaceVariant
        : colorScheme.onSurface;
    final actionLabel = openDestinationLabel(item);
    final hasDeepLink = resolveDeepLink(item) != null && actionLabel != null;

    final borderColor = vm.isUnread
        ? severityColor.withValues(alpha: 0.35)
        : colorScheme.outlineVariant.withValues(alpha: 0.5);

    return Semantics(
      label: vm.semanticsLabel,
      button: true,
      child: Material(
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor),
        ),
        child: InkWell(
          key: Key('notification_item_${vm.notificationId}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onToggleRead,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (selectionMode) ...[
                      Checkbox(
                        key: Key('select_checkbox_${vm.notificationId}'),
                        value: isSelected,
                        onChanged: (_) => onTap(),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: severityColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            notificationIconOf(item.type),
                            color: severityColor,
                            size: 22,
                          ),
                        ),
                        if (vm.isUnread)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              key: Key('unread_dot_${vm.notificationId}'),
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  vm.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: vm.isUnread
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: textColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: vm.exactTime,
                                child: Text(
                                  vm.relativeTime,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            vm.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            vm.showVehicleName && vm.vehicleName != null
                                ? '${vm.categoryLabel} · ${vm.vehicleName}'
                                : '${vm.categoryLabel} · ${vm.typeLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                NotificationCardActions(
                  vm: vm,
                  actionLabel: actionLabel,
                  hasDeepLink: hasDeepLink,
                  selectionMode: selectionMode,
                  onTap: onTap,
                  onOpenDeepLink: onOpenDeepLink,
                  onToggleRead: onToggleRead,
                  onDelete: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
