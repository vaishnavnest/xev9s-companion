import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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

  messenger.hideCurrentSnackBar();
  if (count != null) {
    final text = count == 1
        ? 'Marked 1 notification as read'
        : 'Marked $count notifications as read';
    messenger.showSnackBar(SnackBar(content: Text(text)));
  } else {
    messenger.showSnackBar(
      SnackBar(
        content: const Text("Couldn't mark all as read. Try again."),
        action: SnackBarAction(label: 'Retry', onPressed: onRetry),
      ),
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
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text("Couldn't update. Try again.")),
      );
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
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Notification deleted' : "Couldn't delete. Try again.",
        ),
      ),
    );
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
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            deleted == 1
                ? 'Deleted 1 notification'
                : 'Deleted $deleted notifications',
          ),
        ),
      );
  } else {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text("Couldn't delete. Try again.")),
      );
  }
}
