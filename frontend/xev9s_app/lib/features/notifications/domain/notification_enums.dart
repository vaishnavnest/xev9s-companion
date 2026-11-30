/// Notification event types supported by the XEV 9S Companion app (UC-08).
enum NotificationType {
  lowBattery('LOW_BATTERY'),
  chargingStarted('CHARGING_STARTED'),
  chargingCompleted('CHARGING_COMPLETED'),
  chargingInterrupted('CHARGING_INTERRUPTED'),
  vehicleUnlocked('VEHICLE_UNLOCKED'),
  commandFailed('COMMAND_FAILED'),
  commandTimedOut('COMMAND_TIMED_OUT'),
  vehicleOffline('VEHICLE_OFFLINE'),
  connectivityRestored('CONNECTIVITY_RESTORED'),
  tripCompleted('TRIP_COMPLETED'),
  unknown('UNKNOWN');

  const NotificationType(this.wireValue);

  final String wireValue;

  static NotificationType fromApi(String? value) {
    if (value == null || value.trim().isEmpty) return NotificationType.unknown;
    final normalized = value.trim().toUpperCase();
    if (normalized == 'BATTERY_LOW') return NotificationType.lowBattery;
    if (normalized == 'CONNECTIVITY_LOST') {
      return NotificationType.vehicleOffline;
    }
    for (final item in NotificationType.values) {
      if (item.wireValue == normalized) return item;
    }
    return NotificationType.unknown;
  }

  String toApi() => wireValue;
}

/// High-level category of a notification (UC-08).
enum NotificationCategory {
  battery('BATTERY'),
  charging('CHARGING'),
  vehicle('VEHICLE'),
  remoteOperation('REMOTE_OPERATION'),
  connectivity('CONNECTIVITY'),
  unknown('UNKNOWN');

  const NotificationCategory(this.wireValue);

  final String wireValue;

  static NotificationCategory fromApi(String? value) {
    if (value == null || value.trim().isEmpty) {
      return NotificationCategory.unknown;
    }
    final normalized = value.trim().toUpperCase();
    for (final item in NotificationCategory.values) {
      if (item.wireValue == normalized) return item;
    }
    return NotificationCategory.unknown;
  }

  String toApi() => wireValue;
}

/// Deep-link target screen identifiers (UC-08).
enum AppScreen {
  home('HOME'),
  location('LOCATION'),
  charging('CHARGING'),
  controls('CONTROLS'),
  trips('TRIPS'),
  drivingEnergy('DRIVING_ENERGY'),
  notifications('NOTIFICATIONS'),
  profile('PROFILE'),
  unknown('UNKNOWN');

  const AppScreen(this.wireValue);

  final String wireValue;

  static AppScreen fromApi(String? value) {
    if (value == null || value.trim().isEmpty) return AppScreen.unknown;
    final normalized = value.trim().toUpperCase();
    for (final item in AppScreen.values) {
      if (item.wireValue == normalized) return item;
    }
    return AppScreen.unknown;
  }

  String toApi() => wireValue;
}

/// Visual severity derived from [NotificationType].
enum NotificationSeverity {
  warning,
  success,
  info,
}
