import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import '../application/notification_navigation.dart';
import '../application/notifications_provider.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';
import '../domain/notification_helpers.dart';

/// Empty state classification for the notifications list screen (UC-08).
enum NotificationEmptyKind {
  notEmpty,
  none,
  unreadOnly,
  filtered,
}

/// Pure function determining which empty state to display.
NotificationEmptyKind resolveNotificationEmptyKind({
  required List<AppNotification> items,
  required NotificationsFilters filters,
}) {
  if (items.isNotEmpty) return NotificationEmptyKind.notEmpty;
  if (filters.unreadOnly &&
      filters.category == null &&
      !filters.currentVehicleOnly) {
    return NotificationEmptyKind.unreadOnly;
  }
  if (filters.hasActiveFilters) {
    return NotificationEmptyKind.filtered;
  }
  return NotificationEmptyKind.none;
}

/// Formats an exact local date/time string for tooltips and detail views.
String formatNotificationExactTime(DateTime occurredAt) {
  final local = occurredAt.toLocal();
  return DateFormat('MMM d, yyyy · HH:mm').format(local);
}

/// Classifies a notification timestamp into `'TODAY'` or `'EARLIER'`
/// relative to [now] in local time.
String notificationDaySection(DateTime occurredAt, {DateTime? now}) {
  final localNow = (now ?? DateTime.now()).toLocal();
  final localItem = occurredAt.toLocal();
  if (localNow.year == localItem.year &&
      localNow.month == localItem.month &&
      localNow.day == localItem.day) {
    return 'TODAY';
  }
  return 'EARLIER';
}

/// Formats a relative time string for recent notifications, falling back to
/// [formatNotificationExactTime] when older than 7 days.
String formatNotificationRelativeTime(
  DateTime occurredAt, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final diff = reference.difference(occurredAt);
  if (diff.isNegative || diff.inSeconds < 60) {
    return 'Just now';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}m ago';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}h ago';
  }
  if (diff.inDays < 7) {
    return '${diff.inDays}d ago';
  }
  return formatNotificationExactTime(occurredAt);
}

/// Returns the user-facing button label for a notification's deep-link target,
/// or `null` when no deep link is available.
String? openDestinationLabel(AppNotification notification) {
  final link = notification.link;
  if (link == null) return null;
  final hasRef = link.referenceId != null && link.referenceId!.isNotEmpty;

  switch (link.screen) {
    case AppScreen.home:
      return 'Open home';
    case AppScreen.location:
      return 'Open location';
    case AppScreen.charging:
      return hasRef ? 'Open charging session' : 'Open charging';
    case AppScreen.controls:
      return 'Open remote controls';
    case AppScreen.trips:
      return hasRef ? 'Open trip' : 'Open trips';
    case AppScreen.drivingEnergy:
      return 'Open driving & energy';
    case AppScreen.notifications:
      return 'Open notifications';
    case AppScreen.profile:
      return 'Open profile';
    case AppScreen.unknown:
      return null;
  }
}

/// Pure view-model for a single notification list item.
class NotificationItemViewModel extends Equatable {
  const NotificationItemViewModel({
    required this.notificationId,
    required this.title,
    required this.message,
    required this.typeLabel,
    required this.categoryLabel,
    required this.severity,
    required this.isUnread,
    required this.isQuieter,
    required this.showVehicleName,
    this.vehicleName,
    required this.relativeTime,
    required this.exactTime,
    required this.semanticsLabel,
  });

  factory NotificationItemViewModel.fromNotification(
    AppNotification n, {
    required Map<String, String> vehicleNames,
    required int vehicleCount,
    DateTime? now,
  }) {
    final isUnread = !n.read;
    final showVehicleName = vehicleCount > 1;
    final vehicleName =
        showVehicleName ? lookupVehicleName(vehicleNames, n.vehicleId) : null;
    final typeLabel = notificationTypeLabel(n.type);
    final categoryLabel = notificationCategoryLabel(n.category);
    final relativeTime = formatNotificationRelativeTime(n.occurredAt, now: now);
    final exactTime = formatNotificationExactTime(n.occurredAt);

    final statusWord = isUnread ? 'Unread' : 'Read';
    final vehiclePart = vehicleName != null ? ', $vehicleName' : '';
    final semanticsLabel =
        '$statusWord $categoryLabel notification: ${n.title}. ${n.message}$vehiclePart, $relativeTime';

    return NotificationItemViewModel(
      notificationId: n.notificationId,
      title: n.title,
      message: n.message,
      typeLabel: typeLabel,
      categoryLabel: categoryLabel,
      severity: severityOf(n.type),
      isUnread: isUnread,
      isQuieter: !isUnread,
      showVehicleName: showVehicleName,
      vehicleName: vehicleName,
      relativeTime: relativeTime,
      exactTime: exactTime,
      semanticsLabel: semanticsLabel,
    );
  }

  final String notificationId;
  final String title;
  final String message;
  final String typeLabel;
  final String categoryLabel;
  final NotificationSeverity severity;
  final bool isUnread;
  final bool isQuieter;
  final bool showVehicleName;
  final String? vehicleName;
  final String relativeTime;
  final String exactTime;
  final String semanticsLabel;

  @override
  List<Object?> get props => [
        notificationId,
        title,
        message,
        typeLabel,
        categoryLabel,
        severity,
        isUnread,
        isQuieter,
        showVehicleName,
        vehicleName,
        relativeTime,
        exactTime,
        semanticsLabel,
      ];
}
