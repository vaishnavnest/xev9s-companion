import 'package:equatable/equatable.dart';

import '../../../core/constants/app_constants.dart';
import '../../notifications/domain/notification_enums.dart';
import 'unit_preferences.dart';

export 'unit_preferences.dart';

/// Notification alert preferences.
class NotificationPreferences extends Equatable {
  const NotificationPreferences({
    required this.enabledTypes,
    this.lowBatteryThresholdPercent = AppConstants.lowBatteryThresholdDefault,
  });

  /// All concrete [NotificationType] values excluding [NotificationType.unknown].
  static final Set<NotificationType> allTypes = NotificationType.values
      .where((t) => t != NotificationType.unknown)
      .toSet();

  factory NotificationPreferences.defaults() => NotificationPreferences(
    enabledTypes: Set<NotificationType>.from(allTypes),
    lowBatteryThresholdPercent: AppConstants.lowBatteryThresholdDefault,
  );

  final Set<NotificationType> enabledTypes;
  final int lowBatteryThresholdPercent;

  NotificationPreferences copyWith({
    Set<NotificationType>? enabledTypes,
    int? lowBatteryThresholdPercent,
  }) {
    return NotificationPreferences(
      enabledTypes: enabledTypes ?? this.enabledTypes,
      lowBatteryThresholdPercent:
          lowBatteryThresholdPercent ?? this.lowBatteryThresholdPercent,
    );
  }

  factory NotificationPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return NotificationPreferences.defaults();

    final rawTypes = json['enabledTypes'] ?? json['enabled_types'];
    final Set<NotificationType> parsedTypes;
    if (rawTypes is List) {
      parsedTypes = rawTypes
          .whereType<String>()
          .map(NotificationType.fromApi)
          .where((t) => t != NotificationType.unknown)
          .toSet();
    } else {
      // Missing enabledTypes -> assume all types enabled.
      parsedTypes = Set<NotificationType>.from(allTypes);
    }

    final rawThreshold =
        json['lowBatteryThresholdPercent'] ??
        json['low_battery_threshold_percent'];
    final int threshold;
    if (rawThreshold is num) {
      threshold = rawThreshold.round().clamp(
        AppConstants.lowBatteryThresholdMin,
        AppConstants.lowBatteryThresholdMax,
      );
    } else {
      threshold = AppConstants.lowBatteryThresholdDefault;
    }

    return NotificationPreferences(
      enabledTypes: parsedTypes,
      lowBatteryThresholdPercent: threshold,
    );
  }

  Map<String, dynamic> toJson() {
    final sorted =
        enabledTypes
            .where((t) => t != NotificationType.unknown)
            .map((t) => t.toApi())
            .toList()
          ..sort();
    return {
      'enabledTypes': sorted,
      'lowBatteryThresholdPercent': lowBatteryThresholdPercent,
    };
  }

  @override
  List<Object?> get props => [enabledTypes, lowBatteryThresholdPercent];
}

/// Top-level user preferences model for GET/PUT `/users/me/preferences`.
class Preferences extends Equatable {
  const Preferences({
    required this.notifications,
    this.units = const UnitPreferences(),
  });

  factory Preferences.defaults() => Preferences(
    notifications: NotificationPreferences.defaults(),
    units: const UnitPreferences(),
  );

  final NotificationPreferences notifications;
  final UnitPreferences units;

  Preferences copyWith({
    NotificationPreferences? notifications,
    UnitPreferences? units,
  }) {
    return Preferences(
      notifications: notifications ?? this.notifications,
      units: units ?? this.units,
    );
  }

  factory Preferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return Preferences.defaults();
    final rawNotif = json['notifications'];
    final rawUnits = json['units'];
    return Preferences(
      notifications: NotificationPreferences.fromJson(
        rawNotif is Map<String, dynamic> ? rawNotif : null,
      ),
      units: UnitPreferences.fromJson(
        rawUnits is Map<String, dynamic> ? rawUnits : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'notifications': notifications.toJson(),
    'units': units.toJson(),
  };

  @override
  List<Object?> get props => [notifications, units];
}
