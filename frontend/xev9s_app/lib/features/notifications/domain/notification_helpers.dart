import '../../../core/constants/app_constants.dart';
import 'app_notification.dart';
import 'notification_enums.dart';

/// Maps a [NotificationType] to its semantic severity.
NotificationSeverity severityOf(NotificationType type) {
  switch (type) {
    case NotificationType.lowBattery:
    case NotificationType.commandFailed:
    case NotificationType.commandTimedOut:
    case NotificationType.vehicleOffline:
    case NotificationType.chargingInterrupted:
      return NotificationSeverity.warning;
    case NotificationType.chargingCompleted:
    case NotificationType.connectivityRestored:
    case NotificationType.tripCompleted:
      return NotificationSeverity.success;
    case NotificationType.chargingStarted:
    case NotificationType.vehicleUnlocked:
    case NotificationType.unknown:
      return NotificationSeverity.info;
  }
}

/// Resolves an [AppNotification]'s deep-link destination route, or `null`
/// if no valid deep-link target exists.
String? resolveDeepLink(AppNotification notification) {
  final link = notification.link;
  if (link == null) return null;

  final refId = link.referenceId;
  final hasRef = refId != null && refId.isNotEmpty;

  switch (link.screen) {
    case AppScreen.home:
      return '/home';
    case AppScreen.location:
      return '/location';
    case AppScreen.charging:
      return hasRef
          ? '/charging/sessions/${Uri.encodeComponent(refId)}'
          : '/charging';
    case AppScreen.controls:
      return '/controls';
    case AppScreen.trips:
      return hasRef ? '/trips/${Uri.encodeComponent(refId)}' : '/trips';
    case AppScreen.drivingEnergy:
      return '/analytics';
    case AppScreen.notifications:
      return '/notifications';
    case AppScreen.profile:
      return '/profile';
    case AppScreen.unknown:
      return null;
  }
}

/// Formats the unread badge label for [count].
/// Returns empty string for <= 0, `"1"`..`"99"` up to [AppConstants.unreadBadgeMax],
/// and `"99+"` above.
String unreadBadgeLabel(int count) {
  if (count <= 0) return '';
  if (count > AppConstants.unreadBadgeMax) {
    return '${AppConstants.unreadBadgeMax}+';
  }
  return '$count';
}

/// Pure text label for [NotificationType].
String notificationTypeLabel(NotificationType type) {
  switch (type) {
    case NotificationType.lowBattery:
      return 'Low battery';
    case NotificationType.chargingStarted:
      return 'Charging started';
    case NotificationType.chargingCompleted:
      return 'Charging completed';
    case NotificationType.chargingInterrupted:
      return 'Charging interrupted';
    case NotificationType.vehicleUnlocked:
      return 'Vehicle unlocked';
    case NotificationType.commandFailed:
      return 'Command failed';
    case NotificationType.commandTimedOut:
      return 'Command timed out';
    case NotificationType.vehicleOffline:
      return 'Vehicle offline';
    case NotificationType.connectivityRestored:
      return 'Connectivity restored';
    case NotificationType.tripCompleted:
      return 'Trip completed';
    case NotificationType.unknown:
      return 'Notification';
  }
}

/// Pure text label for [NotificationCategory].
String notificationCategoryLabel(NotificationCategory category) {
  switch (category) {
    case NotificationCategory.battery:
      return 'Battery';
    case NotificationCategory.charging:
      return 'Charging';
    case NotificationCategory.vehicle:
      return 'Vehicle';
    case NotificationCategory.remoteOperation:
      return 'Remote operation';
    case NotificationCategory.connectivity:
      return 'Connectivity';
    case NotificationCategory.unknown:
      return 'General';
  }
}
