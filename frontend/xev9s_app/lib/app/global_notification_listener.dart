import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../core/constants/app_constants.dart';
import '../core/realtime/realtime_providers.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/notifications/application/notification_detail_provider.dart';
import '../features/notifications/application/unread_count_provider.dart';
import '../features/notifications/domain/app_notification.dart';
import '../features/notifications/domain/notification_enums.dart';
import '../features/vehicles/domain/realtime_event.dart';
import 'announced_command_ids_provider.dart';
import 'router.dart';

/// Pure banner payload produced by [NotificationBannerCoordinator].
class NotificationBannerPayload extends Equatable {
  const NotificationBannerPayload._({
    required this.isBurst,
    required this.title,
    required this.message,
    required this.targetRoute,
  });

  factory NotificationBannerPayload.single(AppNotification notification) {
    final encodedId = Uri.encodeComponent(notification.notificationId);
    return NotificationBannerPayload._(
      isBurst: false,
      title: notification.title,
      message: notification.message,
      targetRoute: '/notifications/$encodedId',
    );
  }

  factory NotificationBannerPayload.burst(int count) {
    return NotificationBannerPayload._(
      isBurst: true,
      title: '$count new notifications',
      message: '',
      targetRoute: '/notifications',
    );
  }

  final bool isBurst;
  final String title;
  final String message;
  final String targetRoute;

  @override
  List<Object?> get props => [isBurst, title, message, targetRoute];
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

/// Global listener placed above the router that surfaces in-app notification
/// banners for live `notification.created` events (UC-08).
class GlobalNotificationListener extends ConsumerStatefulWidget {
  const GlobalNotificationListener({
    super.key,
    required this.child,
    this.now,
  });

  final Widget child;
  final DateTime Function()? now;

  @override
  ConsumerState<GlobalNotificationListener> createState() =>
      _GlobalNotificationListenerState();
}

class _GlobalNotificationListenerState
    extends ConsumerState<GlobalNotificationListener> {
  late final NotificationBannerCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    _coordinator = NotificationBannerCoordinator(now: widget.now);
  }

  @override
  Widget build(BuildContext context) {
    // Keep unreadCountProvider alive while app is mounted.
    ref.listen<int>(unreadCountProvider, (_, _) {});

    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if (next is! AuthAuthenticated) {
        _coordinator.reset();
      }
    });

    ref.listen<AsyncValue<RealtimeEvent>>(realtimeEventsProvider, (prev, next) {
      next.whenData(_onRealtimeEvent);
    });

    return widget.child;
  }

  void _onRealtimeEvent(RealtimeEvent event) {
    if (event.type != RealtimeEventType.notificationCreated) return;
    final raw = event.rawData;
    if (raw == null) return;

    final AppNotification notification;
    try {
      notification = AppNotification.fromJson(raw);
    } catch (_) {
      return;
    }

    final isAuthenticated =
        ref.read(authControllerProvider) is AuthAuthenticated;
    final router = ref.read(routerProvider);
    final currentPath = router.routerDelegate.currentConfiguration.uri.path;
    final announcedIds = ref.read(announcedCommandIdsProvider);

    final payload = _coordinator.evaluate(
      notification: notification,
      isAuthenticated: isAuthenticated,
      currentPath: currentPath,
      announcedCommandIds: announcedIds,
    );
    if (payload == null) return;

    ref.read(liveNotificationCacheProvider.notifier).put(notification);
    _showBanner(payload);
  }

  void _showBanner(NotificationBannerPayload payload) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final contentText = payload.isBurst
        ? payload.title
        : '${payload.title}: ${payload.message}';

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          showCloseIcon: true,
          content: Semantics(
            liveRegion: true,
            child: Text(
              contentText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          action: SnackBarAction(
            label: 'View',
            onPressed: () {
              messenger.hideCurrentSnackBar();
              ref.read(routerProvider).go(payload.targetRoute);
            },
          ),
        ),
      );
  }
}
