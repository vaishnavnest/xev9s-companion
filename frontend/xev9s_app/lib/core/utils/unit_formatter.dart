import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/application/preferences_provider.dart';
import '../../features/profile/domain/preferences.dart';
import 'formatters.dart';
import 'unit_conversion.dart';

/// Unit-aware display formatter built from [UnitPreferences].
/// Preserves the contract rule: `null` -> `"-"`, never `"0"`.
class UnitFormatter {
  const UnitFormatter([this.units = const UnitPreferences()]);

  final UnitPreferences units;

  bool get isMiles => units.distance == DistanceUnit.miles;
  bool get isFahrenheit => units.temperature == TemperatureUnit.fahrenheit;

  String get distanceUnitLabel => units.distance.shortLabel;
  String get speedUnitLabel => isMiles ? 'mph' : 'km/h';
  String get efficiencyUnitLabel => isMiles ? 'kWh/100 mi' : 'kWh/100 km';
  String get temperatureUnitLabel => units.temperature.shortLabel;

  /// Converts a distance in kilometres to the active display unit, or `null`.
  double? convertDistance(num? km) {
    if (km == null) return null;
    final value = km.toDouble();
    return isMiles ? kmToMiles(value) : value;
  }

  /// Formats distance in km or mi, e.g. `"12.4 km"` or `"7.7 mi"`.
  String formatDistance(num? km) {
    final converted = convertDistance(km);
    if (converted == null) return Formatters.nullPlaceholder;
    return '${converted.toStringAsFixed(1)} $distanceUnitLabel';
  }

  /// Formats estimated range (same unit/precision as distance).
  String formatRange(num? km) => formatDistance(km);

  /// Formats speed in km/h or mph, e.g. `"35 km/h"` or `"22 mph"`.
  String formatSpeed(num? kmh) {
    if (kmh == null) return Formatters.nullPlaceholder;
    final value = kmh.toDouble();
    final converted = isMiles ? kmhToMph(value) : value;
    return '${converted.round()} $speedUnitLabel';
  }

  /// Formats energy efficiency, e.g. `"17.1 kWh/100 km"` or `"27.5 kWh/100 mi"`.
  String formatEfficiency(num? kwhPer100Km) {
    if (kwhPer100Km == null) return Formatters.nullPlaceholder;
    final value = kwhPer100Km.toDouble();
    final converted = isMiles ? kwhPer100KmToKwhPer100Miles(value) : value;
    return '${converted.toStringAsFixed(1)} $efficiencyUnitLabel';
  }

  /// Formats temperature in °C or °F, e.g. `"21 °C"` or `"70 °F"`.
  String formatTemperature(num? celsius) {
    if (celsius == null) return Formatters.nullPlaceholder;
    final value = celsius.toDouble();
    final converted = isFahrenheit ? celsiusToFahrenheit(value) : value;
    return '${converted.round()} $temperatureUnitLabel';
  }
}

/// Provides a [UnitFormatter] that rebuilds whenever [unitPreferencesProvider] changes.
final unitFormatterProvider = Provider<UnitFormatter>((ref) {
  final units = ref.watch(unitPreferencesProvider);
  return UnitFormatter(units);
});
