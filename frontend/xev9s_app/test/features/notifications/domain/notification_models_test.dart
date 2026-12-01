import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/notifications/domain/notification_helpers.dart';

void main() {
  group('AppNotification.fromJson', () {
    test('parses complete notification with link', () {
      final json = {
        'notificationId': 'notif_001',
        'vehicleId': 'veh_9S0001',
        'type': 'CHARGING_COMPLETED',
        'category': 'CHARGING',
        'title': 'Charging completed',
        'message': 'Reached 80% target.',
        'occurredAt': '2026-11-24T10:00:00.000Z',
        'read': false,
        'link': {
          'screen': 'CHARGING',
          'referenceId': 'ses_01',
        },
      };

      final n = AppNotification.fromJson(json);
      expect(n.notificationId, 'notif_001');
      expect(n.vehicleId, 'veh_9S0001');
      expect(n.type, NotificationType.chargingCompleted);
      expect(n.category, NotificationCategory.charging);
      expect(n.title, 'Charging completed');
      expect(n.message, 'Reached 80% target.');
      expect(n.occurredAt, DateTime.utc(2026, 11, 24, 10));
      expect(n.read, isFalse);
      expect(n.link?.screen, AppScreen.charging);
      expect(n.link?.referenceId, 'ses_01');
      expect(n.copyWith(read: true).read, isTrue);
    });

    test('parses null link and unknown enums without throwing', () {
      final json = {
        'notificationId': 'notif_002',
        'vehicleId': 'veh_9S0001',
        'type': 'FUTURE_EVENT',
        'category': 'FUTURE_CAT',
        'title': 'Future event',
        'message': 'Details here.',
        'occurredAt': '2026-11-24T10:00:00.000Z',
        'read': true,
        'link': null,
      };

      final n = AppNotification.fromJson(json);
      expect(n.type, NotificationType.unknown);
      expect(n.category, NotificationCategory.unknown);
      expect(n.link, isNull);
    });

    test('throws FormatException when required fields are missing', () {
      final base = <String, dynamic>{
        'notificationId': 'notif_003',
        'vehicleId': 'veh_9S0001',
        'type': 'LOW_BATTERY',
        'category': 'BATTERY',
        'title': 'Low battery',
        'message': 'Battery at 15%',
        'occurredAt': '2026-11-24T10:00:00.000Z',
        'read': false,
      };

      for (final key in [
        'notificationId',
        'vehicleId',
        'type',
        'message',
        'occurredAt',
        'read',
      ]) {
        final copy = Map<String, dynamic>.from(base)..remove(key);
        expect(
          () => AppNotification.fromJson(copy),
          throwsA(isA<FormatException>()),
          reason: 'Missing $key should throw FormatException',
        );
      }
    });

    test('parses backend snake_case NotificationResponse shape with metadata', () {
      final json = {
        'notification_id': 'notif_be_1',
        'vehicle_id': 'veh_9S0001',
        'event_type': 'battery_low',
        'message': 'Battery dropped to 15%.',
        'metadata': {'session_id': 'ses_123'},
        'is_read': false,
        'created_at': '2026-11-30T10:00:00Z',
      };

      final n = AppNotification.fromJson(json);
      expect(n.notificationId, 'notif_be_1');
      expect(n.vehicleId, 'veh_9S0001');
      expect(n.type, NotificationType.lowBattery);
      expect(n.category, NotificationCategory.battery);
      expect(n.title, 'Low battery');
      expect(n.read, isFalse);
      expect(n.link?.screen, AppScreen.charging);
      expect(n.link?.referenceId, 'ses_123');

      final offline = AppNotification.fromJson({
        ...json,
        'event_type': 'connectivity_lost',
      });
      expect(offline.type, NotificationType.vehicleOffline);
      expect(offline.category, NotificationCategory.connectivity);
      expect(offline.link?.screen, AppScreen.location);
    });
  });

  group('severityOf', () {
    test('maps all 10 notification types and unknown', () {
      expect(severityOf(NotificationType.lowBattery), NotificationSeverity.warning);
      expect(severityOf(NotificationType.commandFailed), NotificationSeverity.warning);
      expect(severityOf(NotificationType.commandTimedOut), NotificationSeverity.warning);
      expect(severityOf(NotificationType.vehicleOffline), NotificationSeverity.warning);
      expect(severityOf(NotificationType.chargingInterrupted), NotificationSeverity.warning);

      expect(severityOf(NotificationType.chargingCompleted), NotificationSeverity.success);
      expect(severityOf(NotificationType.connectivityRestored), NotificationSeverity.success);
      expect(severityOf(NotificationType.tripCompleted), NotificationSeverity.success);

      expect(severityOf(NotificationType.chargingStarted), NotificationSeverity.info);
      expect(severityOf(NotificationType.vehicleUnlocked), NotificationSeverity.info);
      expect(severityOf(NotificationType.unknown), NotificationSeverity.info);
    });
  });

  group('resolveDeepLink', () {
    AppNotification makeWithLink(AppScreen screen, String? refId) {
      return AppNotification(
        notificationId: 'n1',
        vehicleId: 'v1',
        type: NotificationType.chargingStarted,
        category: NotificationCategory.charging,
        title: 't',
        message: 'm',
        occurredAt: DateTime.utc(2026, 11, 24),
        read: false,
        link: NotificationLink(screen: screen, referenceId: refId),
      );
    }

    test('resolves all AppScreen values with and without referenceId', () {
      expect(resolveDeepLink(makeWithLink(AppScreen.home, null)), '/home');
      expect(resolveDeepLink(makeWithLink(AppScreen.location, null)), '/location');
      expect(resolveDeepLink(makeWithLink(AppScreen.charging, null)), '/charging');
      expect(
        resolveDeepLink(makeWithLink(AppScreen.charging, 'ses_1')),
        '/charging/sessions/ses_1',
      );
      expect(resolveDeepLink(makeWithLink(AppScreen.controls, null)), '/controls');
      expect(resolveDeepLink(makeWithLink(AppScreen.controls, 'cmd_1')), '/controls');
      expect(resolveDeepLink(makeWithLink(AppScreen.trips, null)), '/trips');
      expect(resolveDeepLink(makeWithLink(AppScreen.trips, 'trp_1')), '/trips/trp_1');
      expect(resolveDeepLink(makeWithLink(AppScreen.drivingEnergy, null)), '/analytics');
      expect(resolveDeepLink(makeWithLink(AppScreen.notifications, null)), '/notifications');
      expect(resolveDeepLink(makeWithLink(AppScreen.profile, null)), '/profile');
      expect(resolveDeepLink(makeWithLink(AppScreen.unknown, null)), isNull);
    });

    test('returns null when link is null and encodes unsafe referenceId characters', () {
      final noLink = AppNotification(
        notificationId: 'n1',
        vehicleId: 'v1',
        type: NotificationType.lowBattery,
        category: NotificationCategory.battery,
        title: 't',
        message: 'm',
        occurredAt: DateTime.utc(2026, 11, 24),
        read: false,
      );
      expect(resolveDeepLink(noLink), isNull);

      expect(
        resolveDeepLink(makeWithLink(AppScreen.trips, 'trp/a b?c')),
        '/trips/trp%2Fa%20b%3Fc',
      );
    });
  });

  group('unreadBadgeLabel', () {
    test('formats counts 0, 1, 99, 100, 250', () {
      expect(unreadBadgeLabel(0), '');
      expect(unreadBadgeLabel(-3), '');
      expect(unreadBadgeLabel(1), '1');
      expect(unreadBadgeLabel(99), '99');
      expect(unreadBadgeLabel(100), '99+');
      expect(unreadBadgeLabel(250), '99+');
    });
  });
}
