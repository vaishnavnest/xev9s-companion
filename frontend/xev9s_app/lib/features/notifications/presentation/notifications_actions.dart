import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../application/notifications_provider.dart';
import '../domain/app_notification.dart';

Future<void> markAllNotificationsRead({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required VoidCallback onRetry,
}) async {
  final count = await ref.read(notificationsProvider.notifier).markAllRead();
  if (!isMounted() || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  if (count != null) {
    final text = count == 1
        ? 'Marked 1 notification as read'
        : 'Marked $count notifications as read';
    showAppNotificationBanner(
      messenger: messenger,
      title: text,
      icon: Icons.done_all_rounded,
    );
  } else {
    showAppNotificationBanner(
      messenger: messenger,
      title: "Couldn't mark all as read. Try again.",
      icon: Icons.error_outline_rounded,
      accentColor: AppTheme.errorColor,
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }
}

Future<void> toggleNotificationRead({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required AppNotification item,
  bool? forceRead,
}) async {
  final targetRead = forceRead ?? !item.read;
  if (item.read == targetRead) return;
  final notifier = ref.read(notificationsProvider.notifier);
  final ok = targetRead
      ? await notifier.markRead(item.notificationId)
      : await notifier.markUnread(item.notificationId);
  if (!ok && isMounted() && context.mounted) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      showAppNotificationBanner(
        messenger: messenger,
        title: "Couldn't update. Try again.",
        icon: Icons.error_outline_rounded,
        accentColor: AppTheme.errorColor,
      );
    }
  }
}

Future<void> deleteSingleNotification({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required AppNotification item,
}) async {
  final ok = await ref
      .read(notificationsProvider.notifier)
      .deleteNotification(item.notificationId);
  if (!isMounted() || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger != null) {
    showAppNotificationBanner(
      messenger: messenger,
      title: ok ? 'Notification deleted' : "Couldn't delete. Try again.",
      icon: ok ? Icons.delete_outline_rounded : Icons.error_outline_rounded,
      accentColor: ok ? null : AppTheme.errorColor,
    );
  }
}

Future<void> deleteSelectedNotifications({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required Set<String> selectedIds,
  required VoidCallback onDeleted,
}) async {
  if (selectedIds.isEmpty) return;
  final count = selectedIds.length;
  final confirmed = await ConfirmDialog.show(
    context,
    title: count == 1 ? 'Delete notification?' : 'Delete $count notifications?',
    content: 'This action cannot be undone.',
    confirmLabel: 'Delete',
    isDestructive: true,
  );
  if (!confirmed || !isMounted() || !context.mounted) return;

  final deleted = await ref
      .read(notificationsProvider.notifier)
      .deleteSelected(selectedIds.toList(growable: false));
  if (!isMounted() || !context.mounted) return;

  final messenger = ScaffoldMessenger.maybeOf(context);
  if (deleted != null) {
    onDeleted();
    if (messenger != null) {
      showAppNotificationBanner(
        messenger: messenger,
        title: deleted == 1
            ? 'Deleted 1 notification'
            : 'Deleted $deleted notifications',
        icon: Icons.delete_outline_rounded,
      );
    }
  } else if (messenger != null) {
    showAppNotificationBanner(
      messenger: messenger,
      title: "Couldn't delete. Try again.",
      icon: Icons.error_outline_rounded,
      accentColor: AppTheme.errorColor,
    );
  }
}
