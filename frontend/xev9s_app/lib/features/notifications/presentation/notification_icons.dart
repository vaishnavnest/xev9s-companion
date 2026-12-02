import 'package:material_ui/material_ui.dart';

import '../domain/notification_enums.dart';

/// Maps a [NotificationType] to an appropriate Material icon.
IconData notificationIconOf(NotificationType type) {
  switch (type) {
    case NotificationType.lowBattery:
      return Icons.battery_alert_rounded;
    case NotificationType.chargingStarted:
      return Icons.bolt_rounded;
    case NotificationType.chargingCompleted:
      return Icons.battery_charging_full_rounded;
    case NotificationType.chargingInterrupted:
      return Icons.power_off_rounded;
    case NotificationType.vehicleUnlocked:
      return Icons.lock_open_rounded;
    case NotificationType.commandFailed:
      return Icons.error_outline_rounded;
    case NotificationType.commandTimedOut:
      return Icons.timer_off_outlined;
    case NotificationType.vehicleOffline:
      return Icons.cloud_off_rounded;
    case NotificationType.connectivityRestored:
      return Icons.cloud_done_rounded;
    case NotificationType.tripCompleted:
      return Icons.route_rounded;
    case NotificationType.unknown:
      return Icons.notifications_outlined;
  }
}

/// Maps a [NotificationSeverity] to a theme-derived colour.
Color notificationSeverityColor(
  NotificationSeverity severity,
  ColorScheme colorScheme,
) {
  switch (severity) {
    case NotificationSeverity.warning:
      return colorScheme.error;
    case NotificationSeverity.success:
      return colorScheme.primary;
    case NotificationSeverity.info:
      return colorScheme.secondary;
  }
}
