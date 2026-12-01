import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/profile/domain/user_profile.dart';

void main() {
  group('Preferences model', () {
    test('fromJson parses complete payload', () {
      final prefs = Preferences.fromJson({
        'notifications': {
          'enabledTypes': ['LOW_BATTERY', 'TRIP_COMPLETED'],
          'lowBatteryThresholdPercent': 15,
        },
        'units': {
          'distance': 'MILES',
          'temperature': 'FAHRENHEIT',
        },
      });

      expect(
        prefs.notifications.enabledTypes,
        {NotificationType.lowBattery, NotificationType.tripCompleted},
      );
      expect(prefs.notifications.lowBatteryThresholdPercent, 15);
      expect(prefs.units.distance, DistanceUnit.miles);
      expect(prefs.units.temperature, TemperatureUnit.fahrenheit);
    });

    test('fromJson tolerates missing sections and unknown enums', () {
      final prefs = Preferences.fromJson({
        'notifications': {
          'enabledTypes': ['LOW_BATTERY', 'FUTURE_UNKNOWN_EVENT'],
          'lowBatteryThresholdPercent': 99,
        },
        'units': {
          'distance': 'LIGHTYEARS',
          'temperature': 'KELVIN',
        },
      });

      expect(prefs.notifications.enabledTypes, {NotificationType.lowBattery});
      expect(prefs.notifications.lowBatteryThresholdPercent, 50);
      expect(prefs.units.distance, DistanceUnit.km);
      expect(prefs.units.temperature, TemperatureUnit.celsius);
    });

    test('fromJson with missing enabledTypes enables all types', () {
      final prefs = Preferences.fromJson(const {});
      expect(
        prefs.notifications.enabledTypes,
        NotificationPreferences.allTypes,
      );
      expect(prefs.notifications.lowBatteryThresholdPercent, 20);
      expect(prefs.units.distance, DistanceUnit.km);
      expect(prefs.units.temperature, TemperatureUnit.celsius);
    });

    test('toJson produces exact API shape with sorted enabledTypes', () {
      final prefs = Preferences(
        notifications: NotificationPreferences(
          enabledTypes: {
            NotificationType.tripCompleted,
            NotificationType.lowBattery,
            NotificationType.chargingStarted,
          },
          lowBatteryThresholdPercent: 25,
        ),
        units: const UnitPreferences(
          distance: DistanceUnit.miles,
          temperature: TemperatureUnit.fahrenheit,
        ),
      );

      expect(prefs.toJson(), {
        'notifications': {
          'enabledTypes': [
            'CHARGING_STARTED',
            'LOW_BATTERY',
            'TRIP_COMPLETED',
          ],
          'lowBatteryThresholdPercent': 25,
        },
        'units': {
          'distance': 'MILES',
          'temperature': 'FAHRENHEIT',
        },
      });
    });
  });

  group('UserProfile model', () {
    test('fromJson parses complete and nullable createdAt payloads', () {
      final full = UserProfile.fromJson({
        'userId': 'u1',
        'name': 'Aarav',
        'email': 'a@b.com',
        'createdAt': '2026-01-15T08:30:00.000Z',
        'vehicles': [
          {
            'vehicleId': 'v1',
            'name': 'Car 1',
            'model': 'XEV 9S',
            'identifier': 'VIN1',
            'associationStatus': 'ASSOCIATED',
          },
        ],
      });
      expect(full.userId, 'u1');
      expect(full.name, 'Aarav');
      expect(full.email, 'a@b.com');
      expect(full.createdAt, isNotNull);
      expect(full.vehicles, hasLength(1));

      final minimal = UserProfile.fromJson({
        'userId': 'u2',
        'name': 'Priya',
        'email': 'p@b.com',
      });
      expect(minimal.createdAt, isNull);
      expect(minimal.vehicles, isEmpty);
    });
  });
}
