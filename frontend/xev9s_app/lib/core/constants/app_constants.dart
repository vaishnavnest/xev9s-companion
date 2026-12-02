/// Application-wide constants. Single source of truth for constraints.
class AppConstants {
  AppConstants._();

  /// Minimum allowed password length.
  static const int minPasswordLength = 8;

  /// Maximum allowed password length.
  static const int maxPasswordLength = 128;

  /// Expected length of the vehicle pairing code (digits).
  static const int pairingCodeLength = 6;

  /// Maximum allowed user full name length.
  static const int maxNameLength = 100;

  /// Threshold percentage below which battery level is considered WARNING.
  static const double lowBatteryWarningPercent = 20.0;

  /// Minimum charging target percentage (UC-04).
  static const int chargingTargetMin = 20;

  /// Maximum charging target percentage (UC-04).
  static const int chargingTargetMax = 100;

  /// Slider step size for charging target selection.
  static const int chargingTargetStep = 5;

  /// Default page size for charging sessions history pagination.
  static const int sessionsPageSize = 20;

  /// Polling interval for remote commands when using polling realtime mode or fallback (UC-05).
  static const int commandPollIntervalSeconds = 2;

  /// Silence duration on websocket stream before falling back to safety polling (UC-05).
  static const int commandSilenceBeforeSafetyPollSeconds = 2;

  /// Time after which UI indicates a command is taking longer than expected (UC-05).
  static const int commandClientWaitLimitSeconds = 60;

  /// Window within which an active command is resumed on page build / vehicle change (UC-05).
  static const int commandResumeWindowMinutes = 5;

  /// Default page size for remote commands history pagination (UC-05).
  static const int commandsPageSize = 20;

  /// Default page size for trips history pagination (UC-06).
  static const int tripsPageSize = 20;

  /// Maximum number of route points rendered on the trip detail map (UC-06).
  static const int routeMaxRenderPoints = 500;

  /// Auto-refresh interval in seconds while an ongoing trip is active (UC-06).
  static const int ongoingTripRefreshSeconds = 15;

  /// Available date preset windows for trip filtering (UC-06).
  static const List<String> tripDatePresets = [
    'today',
    'last_7_days',
    'last_30_days',
  ];

  /// Maximum allowed custom date range span in days for analytics & reports (UC-07).
  static const int analyticsMaxCustomRangeDays = 366;

  /// Default page size for reports history pagination (UC-07).
  static const int reportsPageSize = 20;

  /// Initial polling interval in seconds for non-final reports (UC-07).
  static const int reportPollIntervalSeconds = 3;

  /// Back-off cap in seconds for report status polling (UC-07).
  static const int reportPollMaxIntervalSeconds = 10;

  /// Maximum total polling duration in seconds before timing out client-side (UC-07).
  static const int reportPollMaxTotalSeconds = 300;

  /// Maximum visible bars in the analytics trend chart (UC-07).
  static const int chartMaxVisiblePoints = 60;

  /// Default page size for notifications history pagination (UC-08).
  static const int notificationsPageSize = 20;

  /// Maximum numeric unread badge count before showing "99+" (UC-08).
  static const int unreadBadgeMax = 99;

  /// Window in seconds to collapse bursts of live notification banners (UC-08).
  static const int liveBannerCollapseWindowSeconds = 2;

  /// Refresh interval in seconds for unread count in polling or disconnected WS mode (UC-08).
  static const int unreadCountRefreshSeconds = 60;

  /// Maximum number of command IDs retained for duplicate banner suppression (UC-08).
  static const int announcedCommandIdsMax = 50;

  /// Minimum allowed low-battery alert threshold percentage (UC-09).
  static const int lowBatteryThresholdMin = 5;

  /// Maximum allowed low-battery alert threshold percentage (UC-09).
  static const int lowBatteryThresholdMax = 50;

  /// Slider step size for low-battery alert threshold (UC-09).
  static const int lowBatteryThresholdStep = 5;

  /// Default low-battery alert threshold percentage (UC-09).
  static const int lowBatteryThresholdDefault = 20;

  /// Exact international mile to kilometre conversion factor.
  static const double kmPerMile = 1.609344;

  /// SharedPreferences key for cached distance unit preference (UC-09).
  static const String prefKeyDistanceUnit = 'pref_distance_unit';

  /// SharedPreferences key for cached temperature unit preference (UC-09).
  static const String prefKeyTemperatureUnit = 'pref_temperature_unit';

  /// SharedPreferences key for cached low-battery alert threshold (UC-09).
  static const String prefKeyLowBatteryThreshold = 'pref_low_battery_threshold';
}
