import 'package:material_ui/material_ui.dart';

import 'app_notification_banner.dart';

/// Displays a floating, auto-dismissing notification banner via [messenger]
/// with an optional action button and a manual close ("X") button.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
showAppNotificationBanner({
  required ScaffoldMessengerState messenger,
  required String title,
  String? message,
  IconData icon = Icons.notifications_rounded,
  Color? accentColor,
  String actionLabel = 'View',
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  messenger.hideCurrentSnackBar();
  late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
      controller;
  controller = messenger.showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      dismissDirection: DismissDirection.horizontal,
      content: AppNotificationBanner(
        title: title,
        message: message,
        icon: icon,
        accentColor: accentColor,
        actionLabel: actionLabel,
        duration: duration,
        onAction: onAction == null
            ? null
            : () {
                controller.close();
                onAction();
              },
        onDismiss: () => controller.close(),
      ),
    ),
  );
  return controller;
}
