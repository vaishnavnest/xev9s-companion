import 'package:intl/intl.dart';
import '../../../core/utils/unit_conversion.dart';
import '../../notifications/domain/notification_enums.dart';
import '../domain/preferences.dart';

/// Pure Dart view-model helpers for Profile, Edit Profile, and Preferences screens.
/// Contains no Flutter widget dependencies.
class ProfileViewModel {
  ProfileViewModel._();

  /// Computes 1-2 uppercase initials from [name], falling back to `"?"`.
  static String initials(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  /// Formats `"Member since <date>"`, or returns `null` when [createdAt] is null.
  static String? memberSinceLabel(DateTime? createdAt) {
    if (createdAt == null) return null;
    final formatted = DateFormat('MMM d, yyyy').format(createdAt.toLocal());
    return 'Member since $formatted';
  }

  static String distanceSummary(UnitPreferences units) =>
      'Distance: ${units.distance.shortLabel}';

  static String temperatureSummary(UnitPreferences units) =>
      'Temperature: ${units.temperature.shortLabel}';

  static String lowBatterySummary(NotificationPreferences prefs) =>
      'Low battery alert at ${prefs.lowBatteryThresholdPercent}%';

  static String alertsSummary(NotificationPreferences prefs) {
    final total = NotificationPreferences.allTypes.length;
    final enabled = prefs.enabledTypes
        .where((t) => t != NotificationType.unknown)
        .length;
    return '$enabled of $total alerts on';
  }

  /// Ordered notification groups for the Preferences screen.
  /// `TRIP_COMPLETED` is grouped under `Vehicle` as `NotificationCategory` has no `Trips`.
  static const List<(NotificationCategory, List<NotificationType>)>
      notificationGroups = [
    (
      NotificationCategory.battery,
      [NotificationType.lowBattery],
    ),
    (
      NotificationCategory.charging,
      [
        NotificationType.chargingStarted,
        NotificationType.chargingCompleted,
        NotificationType.chargingInterrupted,
      ],
    ),
    (
      NotificationCategory.vehicle,
      [
        NotificationType.vehicleUnlocked,
        NotificationType.tripCompleted,
      ],
    ),
    (
      NotificationCategory.remoteOperation,
      [
        NotificationType.commandFailed,
        NotificationType.commandTimedOut,
      ],
    ),
    (
      NotificationCategory.connectivity,
      [
        NotificationType.vehicleOffline,
        NotificationType.connectivityRestored,
      ],
    ),
  ];

  static String groupTitle(NotificationCategory category) => switch (category) {
        NotificationCategory.battery => 'Battery',
        NotificationCategory.charging => 'Charging',
        NotificationCategory.vehicle => 'Vehicle',
        NotificationCategory.remoteOperation => 'Remote operation',
        NotificationCategory.connectivity => 'Connectivity',
        NotificationCategory.unknown => 'Other',
      };

  static String notificationTypeLabel(NotificationType type) => switch (type) {
        NotificationType.lowBattery => 'Low battery',
        NotificationType.chargingStarted => 'Charging started',
        NotificationType.chargingCompleted => 'Charging completed',
        NotificationType.chargingInterrupted => 'Charging interrupted',
        NotificationType.vehicleUnlocked => 'Vehicle unlocked',
        NotificationType.commandFailed => 'Command failed',
        NotificationType.commandTimedOut => 'Command timed out',
        NotificationType.vehicleOffline => 'Vehicle offline',
        NotificationType.connectivityRestored => 'Connectivity restored',
        NotificationType.tripCompleted => 'Trip completed',
        NotificationType.unknown => 'Unknown',
      };

  static String groupCountLabel(
    Set<NotificationType> enabledTypes,
    List<NotificationType> groupTypes,
  ) {
    final onCount = groupTypes.where(enabledTypes.contains).length;
    return '$onCount of ${groupTypes.length} on';
  }

  /// Live distance conversion preview line using [kmToMiles].
  static String distancePreviewLine(DistanceUnit unit) {
    if (unit == DistanceUnit.km) {
      return 'Example: 100 km = 100.0 km';
    }
    final miles = kmToMiles(100.0);
    return 'Example: 100 km = ${miles.toStringAsFixed(1)} mi';
  }

  /// Live temperature conversion preview line using [celsiusToFahrenheit].
  static String temperaturePreviewLine(TemperatureUnit unit) {
    if (unit == TemperatureUnit.celsius) {
      return 'Example: 21 °C = 21 °C';
    }
    final f = celsiusToFahrenheit(21.0);
    return 'Example: 21 °C = ${f.round()} °F';
  }

  static bool isEditProfileDirty(String currentName, String initialName) {
    return currentName.trim() != initialName.trim();
  }

  static bool isPreferencesDirty(Preferences draft, Preferences saved) {
    return draft != saved;
  }
}
