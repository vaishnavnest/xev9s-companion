import 'package:equatable/equatable.dart';

/// Supported distance display units.
enum DistanceUnit {
  km('KM', 'km'),
  miles('MILES', 'mi');

  const DistanceUnit(this.wireValue, this.shortLabel);

  final String wireValue;
  final String shortLabel;

  static DistanceUnit fromApi(String? value) {
    if (value == null || value.trim().isEmpty) return DistanceUnit.km;
    final normalized = value.trim().toUpperCase();
    for (final item in DistanceUnit.values) {
      if (item.wireValue == normalized) return item;
    }
    return DistanceUnit.km;
  }

  String toApi() => wireValue;
}

/// Supported temperature display units.
enum TemperatureUnit {
  celsius('CELSIUS', '°C'),
  fahrenheit('FAHRENHEIT', '°F');

  const TemperatureUnit(this.wireValue, this.shortLabel);

  final String wireValue;
  final String shortLabel;

  static TemperatureUnit fromApi(String? value) {
    if (value == null || value.trim().isEmpty) return TemperatureUnit.celsius;
    final normalized = value.trim().toUpperCase();
    for (final item in TemperatureUnit.values) {
      if (item.wireValue == normalized) return item;
    }
    return TemperatureUnit.celsius;
  }

  String toApi() => wireValue;
}

/// User-selected display unit preferences.
class UnitPreferences extends Equatable {
  const UnitPreferences({
    this.distance = DistanceUnit.km,
    this.temperature = TemperatureUnit.celsius,
  });

  final DistanceUnit distance;
  final TemperatureUnit temperature;

  UnitPreferences copyWith({
    DistanceUnit? distance,
    TemperatureUnit? temperature,
  }) {
    return UnitPreferences(
      distance: distance ?? this.distance,
      temperature: temperature ?? this.temperature,
    );
  }

  factory UnitPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const UnitPreferences();
    return UnitPreferences(
      distance: DistanceUnit.fromApi(json['distance'] as String?),
      temperature: TemperatureUnit.fromApi(json['temperature'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
    'distance': distance.toApi(),
    'temperature': temperature.toApi(),
  };

  @override
  List<Object?> get props => [distance, temperature];
}
