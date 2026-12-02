import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/profile/presentation/profile_view_model.dart';

void main() {
  group('ProfileViewModel', () {
    test('initials handles single, multi-word, and empty names', () {
      expect(ProfileViewModel.initials('Priya Sharma'), 'PS');
      expect(ProfileViewModel.initials('Aarav'), 'A');
      expect(ProfileViewModel.initials('  '), '?');
      expect(ProfileViewModel.initials(null), '?');
    });

    test('memberSinceLabel returns null when createdAt is null', () {
      expect(ProfileViewModel.memberSinceLabel(null), isNull);
      expect(
        ProfileViewModel.memberSinceLabel(DateTime(2026, 1, 15)),
        contains('Member since'),
      );
    });

    test('preference summaries and group counts', () {
      const units = UnitPreferences(
        distance: DistanceUnit.miles,
        temperature: TemperatureUnit.fahrenheit,
      );
      final notifs = NotificationPreferences(
        enabledTypes: {
          NotificationType.lowBattery,
          NotificationType.chargingStarted,
        },
        lowBatteryThresholdPercent: 25,
      );

      expect(ProfileViewModel.distanceSummary(units), 'Distance: mi');
      expect(ProfileViewModel.temperatureSummary(units), 'Temperature: °F');
      expect(ProfileViewModel.lowBatterySummary(notifs), 'Low battery alert at 25%');
      expect(ProfileViewModel.alertsSummary(notifs), '2 of 10 alerts on');
      expect(
        ProfileViewModel.groupCountLabel(
          notifs.enabledTypes,
          [
            NotificationType.chargingStarted,
            NotificationType.chargingCompleted,
            NotificationType.chargingInterrupted,
          ],
        ),
        '1 of 3 on',
      );
    });

    test('preview lines and dirty-state logic', () {
      expect(
        ProfileViewModel.distancePreviewLine(DistanceUnit.miles),
        'Example: 100 km = 62.1 mi',
      );
      expect(
        ProfileViewModel.temperaturePreviewLine(TemperatureUnit.fahrenheit),
        'Example: 21 °C = 70 °F',
      );

      expect(ProfileViewModel.isEditProfileDirty('Aarav', 'Aarav'), isFalse);
      expect(ProfileViewModel.isEditProfileDirty(' Aarav ', 'Aarav'), isFalse);
      expect(ProfileViewModel.isEditProfileDirty('Priya', 'Aarav'), isTrue);

      final p1 = Preferences.defaults();
      final p2 = p1.copyWith(
        units: const UnitPreferences(distance: DistanceUnit.miles),
      );
      expect(ProfileViewModel.isPreferencesDirty(p1, p1), isFalse);
      expect(ProfileViewModel.isPreferencesDirty(p2, p1), isTrue);
    });
  });
}
