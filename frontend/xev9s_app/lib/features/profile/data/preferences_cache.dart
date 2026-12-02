import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/preferences.dart';

/// Local disk cache for non-sensitive unit and threshold preferences.
/// Stores ONLY distance unit, temperature unit, and low-battery threshold.
class PreferencesCache {
  const PreferencesCache(this._prefs);

  final SharedPreferences? _prefs;

  /// Reads cached [UnitPreferences], falling back to km / celsius.
  UnitPreferences readUnits() {
    final prefs = _prefs;
    if (prefs == null) return const UnitPreferences();
    return UnitPreferences(
      distance: DistanceUnit.fromApi(
        prefs.getString(AppConstants.prefKeyDistanceUnit),
      ),
      temperature: TemperatureUnit.fromApi(
        prefs.getString(AppConstants.prefKeyTemperatureUnit),
      ),
    );
  }

  /// Reads cached low-battery threshold, or `null` if not cached.
  int? readLowBatteryThreshold() {
    final raw = _prefs?.getInt(AppConstants.prefKeyLowBatteryThreshold);
    if (raw == null) return null;
    return raw.clamp(
      AppConstants.lowBatteryThresholdMin,
      AppConstants.lowBatteryThresholdMax,
    );
  }

  /// Persists unit preferences and low-battery threshold to disk.
  Future<void> write(Preferences preferences) async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(
      AppConstants.prefKeyDistanceUnit,
      preferences.units.distance.toApi(),
    );
    await prefs.setString(
      AppConstants.prefKeyTemperatureUnit,
      preferences.units.temperature.toApi(),
    );
    await prefs.setInt(
      AppConstants.prefKeyLowBatteryThreshold,
      preferences.notifications.lowBatteryThresholdPercent,
    );
  }

  /// Clears all cached preference keys (called on logout).
  Future<void> clear() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.remove(AppConstants.prefKeyDistanceUnit);
    await prefs.remove(AppConstants.prefKeyTemperatureUnit);
    await prefs.remove(AppConstants.prefKeyLowBatteryThreshold);
  }
}
