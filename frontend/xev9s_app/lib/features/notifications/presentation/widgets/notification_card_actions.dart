import 'package:material_ui/material_ui.dart';

import '../../domain/notification_enums.dart';
import '../notifications_view_model.dart';

class NotificationCardActions extends StatelessWidget {
  const NotificationCardActions({
    super.key,
    required this.vm,
    required this.actionLabel,
    required this.hasDeepLink,
    required this.selectionMode,
    required this.onTap,
    required this.onOpenDeepLink,
    required this.onToggleRead,
    required this.onDelete,
  });

  final NotificationItemViewModel vm;
  final String? actionLabel;
  final bool hasDeepLink;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onOpenDeepLink;
  final VoidCallback onToggleRead;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        const SizedBox(width: 56),
        if (hasDeepLink &&
            actionLabel != null &&
            vm.severity == NotificationSeverity.warning)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(0, 40),
            ),
            onPressed: selectionMode ? onTap : onOpenDeepLink,
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(actionLabel!),
          )
        else if (hasDeepLink && actionLabel != null)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 40),
            ),
            onPressed: selectionMode ? onTap : onOpenDeepLink,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(actionLabel!),
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        const Spacer(),
        PopupMenuButton<String>(
          key: Key('notification_menu_${vm.notificationId}'),
          tooltip: 'Notification actions',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onSelected: (value) {
            if (value == 'toggle_read') {
              onToggleRead();
            } else if (value == 'delete') {
              onDelete();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem<String>(
              value: 'toggle_read',
              child: Text(vm.isUnread ? 'Mark as read' : 'Mark as unread'),
            ),
            PopupMenuItem<String>(
              value: 'delete',
              child: Row(
                children: [
                  Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Text('Delete', style: TextStyle(color: colorScheme.error)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
