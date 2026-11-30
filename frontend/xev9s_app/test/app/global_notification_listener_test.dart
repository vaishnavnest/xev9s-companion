import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/app/global_notification_listener.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';

void main() {
  DateTime fakeNow = DateTime.utc(2026, 11, 30, 12, 0, 0);

  AppNotification makeNotif({
    required String id,
    bool read = false,
    NotificationType type = NotificationType.chargingCompleted,
    String? referenceId,
  }) {
    return AppNotification(
      notificationId: id,
      vehicleId: 'veh_1',
      type: type,
      category: NotificationCategory.charging,
      title: 'Title $id',
      message: 'Message $id',
      occurredAt: fakeNow,
      read: read,
      link: referenceId != null
          ? NotificationLink(screen: AppScreen.controls, referenceId: referenceId)
          : null,
    );
  }

  setUp(() {
    fakeNow = DateTime.utc(2026, 11, 30, 12, 0, 0);
  });

  test('shows banner for new unread notification off /notifications', () {
    final coord = NotificationBannerCoordinator(now: () => fakeNow);
    final payload = coord.evaluate(
      notification: makeNotif(id: 'n1'),
      isAuthenticated: true,
      currentPath: '/home',
      announcedCommandIds: const [],
    );
    expect(payload, isNotNull);
    expect(payload!.isBurst, isFalse);
    expect(payload.title, 'Title n1');
    expect(payload.targetRoute, '/notifications/n1');
  });

  test('suppresses banner when on /notifications, already read, duplicate id, or logged out', () {
    final coord = NotificationBannerCoordinator(now: () => fakeNow);

    // Logged out
    expect(
      coord.evaluate(
        notification: makeNotif(id: 'n_out'),
        isAuthenticated: false,
        currentPath: '/home',
        announcedCommandIds: const [],
      ),
      isNull,
    );

    // Already read
    expect(
      coord.evaluate(
        notification: makeNotif(id: 'n_read', read: true),
        isAuthenticated: true,
        currentPath: '/home',
        announcedCommandIds: const [],
      ),
      isNull,
    );

    // On /notifications list
    expect(
      coord.evaluate(
        notification: makeNotif(id: 'n_list'),
        isAuthenticated: true,
        currentPath: '/notifications',
        announcedCommandIds: const [],
      ),
      isNull,
    );

    // Duplicate id (even if previously suppressed on /notifications, it's now known)
    expect(
      coord.evaluate(
        notification: makeNotif(id: 'n_list'),
        isAuthenticated: true,
        currentPath: '/home',
        announcedCommandIds: const [],
      ),
      isNull,
    );
  });

  test('suppresses duplicate command outcome banners matching announcedCommandIds', () {
    final coord = NotificationBannerCoordinator(now: () => fakeNow);

    expect(
      coord.evaluate(
        notification: makeNotif(
          id: 'n_cmd_fail',
          type: NotificationType.commandFailed,
          referenceId: 'cmd_7731',
        ),
        isAuthenticated: true,
        currentPath: '/home',
        announcedCommandIds: const ['cmd_7731'],
      ),
      isNull,
    );

    expect(
      coord.evaluate(
        notification: makeNotif(
          id: 'n_cmd_timeout',
          type: NotificationType.commandTimedOut,
          referenceId: 'cmd_7731',
        ),
        isAuthenticated: true,
        currentPath: '/home',
        announcedCommandIds: const ['cmd_7731'],
      ),
      isNull,
    );

    // Different commandId is NOT suppressed
    expect(
      coord.evaluate(
        notification: makeNotif(
          id: 'n_cmd_other',
          type: NotificationType.commandFailed,
          referenceId: 'cmd_9999',
        ),
        isAuthenticated: true,
        currentPath: '/home',
        announcedCommandIds: const ['cmd_7731'],
      ),
      isNotNull,
    );
  });

  test('collapses bursts of 3+ notifications within 2 seconds into one banner', () {
    final coord = NotificationBannerCoordinator(now: () => fakeNow);

    final p1 = coord.evaluate(
      notification: makeNotif(id: 'b1'),
      isAuthenticated: true,
      currentPath: '/home',
      announcedCommandIds: const [],
    );
    expect(p1?.isBurst, isFalse);

    fakeNow = fakeNow.add(const Duration(milliseconds: 500));
    final p2 = coord.evaluate(
      notification: makeNotif(id: 'b2'),
      isAuthenticated: true,
      currentPath: '/home',
      announcedCommandIds: const [],
    );
    expect(p2?.isBurst, isFalse);

    fakeNow = fakeNow.add(const Duration(milliseconds: 500));
    final p3 = coord.evaluate(
      notification: makeNotif(id: 'b3'),
      isAuthenticated: true,
      currentPath: '/home',
      announcedCommandIds: const [],
    );
    expect(p3?.isBurst, isTrue);
    expect(p3?.title, '3 new notifications');
    expect(p3?.targetRoute, '/notifications');
  });
}
