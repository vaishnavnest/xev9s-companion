import 'package:equatable/equatable.dart';

import '../core/constants/app_constants.dart';
import '../features/notifications/domain/app_notification.dart';
import '../features/notifications/domain/notification_enums.dart';

/// Pure banner payload produced by [NotificationBannerCoordinator].
class NotificationBannerPayload extends Equatable {
  const NotificationBannerPayload._({
    required this.isBurst,
    required this.title,
    required this.message,
    required this.targetRoute,
    this.type = NotificationType.unknown,
  });

  factory NotificationBannerPayload.single(AppNotification notification) {
    final encodedId = Uri.encodeComponent(notification.notificationId);
    return NotificationBannerPayload._(
      isBurst: false,
      title: notification.title,
      message: notification.message,
      targetRoute: '/notifications/$encodedId',
      type: notification.type,
    );
  }

  factory NotificationBannerPayload.burst(int count) {
    return NotificationBannerPayload._(
      isBurst: true,
      title: '$count new notifications',
      message: '',
      targetRoute: '/notifications',
      type: NotificationType.unknown,
    );
  }

  final bool isBurst;
  final String title;
  final String message;
  final String targetRoute;
  final NotificationType type;

  @override
  List<Object?> get props => [isBurst, title, message, targetRoute, type];
}

/// Pure coordinator deciding whether an incoming live notification should
/// display an in-app banner, be suppressed, or collapse into a burst summary.
class NotificationBannerCoordinator {
  NotificationBannerCoordinator({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Set<String> _knownIds = <String>{};
  final List<DateTime> _recentTimestamps = <DateTime>[];

  void reset() {
    _knownIds.clear();
    _recentTimestamps.clear();
  }

  NotificationBannerPayload? evaluate({
    required AppNotification notification,
    required bool isAuthenticated,
    required String currentPath,
    required List<String> announcedCommandIds,
  }) {
    if (!isAuthenticated) return null;
    if (!_knownIds.add(notification.notificationId)) return null;
    if (notification.read) return null;

    final isCommandOutcome =
        notification.type == NotificationType.commandFailed ||
        notification.type == NotificationType.commandTimedOut;
    final refId = notification.link?.referenceId;
    if (isCommandOutcome &&
        refId != null &&
        announcedCommandIds.contains(refId)) {
      return null;
    }

    if (currentPath == '/notifications') return null;

    final currentTime = _now();
    final windowStart = currentTime.subtract(
      const Duration(seconds: AppConstants.liveBannerCollapseWindowSeconds),
    );
    _recentTimestamps.removeWhere((t) => t.isBefore(windowStart));
    _recentTimestamps.add(currentTime);

    if (_recentTimestamps.length > 2) {
      return NotificationBannerPayload.burst(_recentTimestamps.length);
    }
    return NotificationBannerPayload.single(notification);
  }
}
