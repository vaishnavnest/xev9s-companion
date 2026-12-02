import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/realtime/realtime_providers.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/notifications/application/notification_detail_provider.dart';
import '../features/notifications/application/unread_count_provider.dart';
import '../features/notifications/domain/app_notification.dart';
import '../features/vehicles/domain/realtime_event.dart';
import 'announced_command_ids_provider.dart';
import 'notification_banner_coordinator.dart';
import 'router.dart';

export 'notification_banner_coordinator.dart';

/// Global listener placed above the router that surfaces in-app notification
/// banners for live `notification.created` events (UC-08).
class GlobalNotificationListener extends ConsumerStatefulWidget {
  const GlobalNotificationListener({super.key, required this.child, this.now});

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
