import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/notifications/application/notifications_provider.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/notifications/presentation/notifications_view_model.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 12, 0);

  AppNotification sample({
    String id = 'n1',
    String vehicleId = 'veh_1',
    bool read = false,
    DateTime? occurredAt,
    NotificationLink? link,
  }) {
    return AppNotification(
      notificationId: id,
      vehicleId: vehicleId,
      type: NotificationType.chargingCompleted,
      category: NotificationCategory.charging,
      title: 'Charging complete',
      message: 'Reached 80%',
      occurredAt: occurredAt ?? now.subtract(const Duration(minutes: 5)),
      read: read,
      link: link,
    );
  }

  group('formatNotificationRelativeTime & formatNotificationExactTime', () {
    test('formats seconds, minutes, hours, days, and >7d exact time', () {
      expect(
        formatNotificationRelativeTime(
          now.subtract(const Duration(seconds: 30)),
          now: now,
        ),
        'Just now',
      );
      expect(
        formatNotificationRelativeTime(
          now.subtract(const Duration(minutes: 12)),
          now: now,
        ),
        '12m ago',
      );
      expect(
        formatNotificationRelativeTime(
          now.subtract(const Duration(hours: 3)),
          now: now,
        ),
        '3h ago',
      );
      expect(
        formatNotificationRelativeTime(
          now.subtract(const Duration(days: 2)),
          now: now,
        ),
        '2d ago',
      );
      final old = now.subtract(const Duration(days: 10));
      expect(
        formatNotificationRelativeTime(old, now: now),
        formatNotificationExactTime(old),
      );
      expect(notificationDaySection(now, now: now), 'TODAY');
      expect(notificationDaySection(old, now: now), 'EARLIER');
    });
  });

  group('NotificationItemViewModel', () {
    test('shows vehicle name only when vehicleCount > 1 and reflects read styling', () {
      final unread = sample(read: false);
      final readItem = sample(read: true);
      final names = {'veh_1': 'XEV 9S White'};

      final singleCarVm = NotificationItemViewModel.fromNotification(
        unread,
        vehicleNames: names,
        vehicleCount: 1,
        now: now,
      );
      expect(singleCarVm.showVehicleName, isFalse);
      expect(singleCarVm.vehicleName, isNull);
      expect(singleCarVm.isUnread, isTrue);
      expect(singleCarVm.isQuieter, isFalse);

      final multiCarVm = NotificationItemViewModel.fromNotification(
        readItem,
        vehicleNames: names,
        vehicleCount: 2,
        now: now,
      );
      expect(multiCarVm.showVehicleName, isTrue);
      expect(multiCarVm.vehicleName, 'XEV 9S White');
      expect(multiCarVm.isUnread, isFalse);
      expect(multiCarVm.isQuieter, isTrue);
    });
  });

  group('resolveNotificationEmptyKind', () {
    test('distinguishes notEmpty, none, unreadOnly, and filtered', () {
      expect(
        resolveNotificationEmptyKind(
          items: [sample()],
          filters: const NotificationsFilters(),
        ),
        NotificationEmptyKind.notEmpty,
      );
      expect(
        resolveNotificationEmptyKind(
          items: const [],
          filters: const NotificationsFilters(),
        ),
        NotificationEmptyKind.none,
      );
      expect(
        resolveNotificationEmptyKind(
          items: const [],
          filters: const NotificationsFilters(unreadOnly: true),
        ),
        NotificationEmptyKind.unreadOnly,
      );
      expect(
        resolveNotificationEmptyKind(
          items: const [],
          filters: const NotificationsFilters(
            category: NotificationCategory.battery,
          ),
        ),
        NotificationEmptyKind.filtered,
      );
      expect(
        resolveNotificationEmptyKind(
          items: const [],
          filters: const NotificationsFilters(
            unreadOnly: true,
            currentVehicleOnly: true,
          ),
        ),
        NotificationEmptyKind.filtered,
      );
    });
  });

  group('openDestinationLabel', () {
    test('returns expected labels for all AppScreen values', () {
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.home)),
        ),
        'Open home',
      );
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.location)),
        ),
        'Open location',
      );
      expect(
        openDestinationLabel(
          sample(
            link: const NotificationLink(
              screen: AppScreen.charging,
              referenceId: 's1',
            ),
          ),
        ),
        'Open charging session',
      );
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.controls)),
        ),
        'Open remote controls',
      );
      expect(
        openDestinationLabel(
          sample(
            link: const NotificationLink(
              screen: AppScreen.trips,
              referenceId: 't1',
            ),
          ),
        ),
        'Open trip',
      );
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.drivingEnergy)),
        ),
        'Open driving & energy',
      );
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.profile)),
        ),
        'Open profile',
      );
      expect(
        openDestinationLabel(
          sample(link: const NotificationLink(screen: AppScreen.unknown)),
        ),
        isNull,
      );
    });
  });
}
