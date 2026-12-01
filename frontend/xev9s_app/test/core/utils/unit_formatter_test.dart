import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/utils/unit_formatter.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';

void main() {
  const kmFormatter = UnitFormatter(
    UnitPreferences(
      distance: DistanceUnit.km,
      temperature: TemperatureUnit.celsius,
    ),
  );
  const miFormatter = UnitFormatter(
    UnitPreferences(
      distance: DistanceUnit.miles,
      temperature: TemperatureUnit.fahrenheit,
    ),
  );

  group('UnitFormatter', () {
    test('returns "-" for null in both unit systems', () {
      for (final f in [kmFormatter, miFormatter]) {
        expect(f.formatDistance(null), '-');
        expect(f.formatRange(null), '-');
        expect(f.formatSpeed(null), '-');
        expect(f.formatEfficiency(null), '-');
        expect(f.formatTemperature(null), '-');
        expect(f.convertDistance(null), isNull);
      }
    });

    test('formats explicit 0 values (never "-")', () {
      expect(kmFormatter.formatDistance(0), '0.0 km');
      expect(kmFormatter.formatSpeed(0), '0 km/h');
      expect(kmFormatter.formatEfficiency(0), '0.0 kWh/100 km');
      expect(kmFormatter.formatTemperature(0), '0 °C');

      expect(miFormatter.formatDistance(0), '0.0 mi');
      expect(miFormatter.formatSpeed(0), '0 mph');
      expect(miFormatter.formatEfficiency(0), '0.0 kWh/100 mi');
      expect(miFormatter.formatTemperature(0), '32 °F');
    });

    test('formats km/celsius values with rounding rules', () {
      expect(kmFormatter.formatDistance(12.44), '12.4 km');
      expect(kmFormatter.formatRange(312.56), '312.6 km');
      expect(kmFormatter.formatSpeed(35.4), '35 km/h');
      expect(kmFormatter.formatSpeed(64.8), '65 km/h');
      expect(kmFormatter.formatEfficiency(17.1), '17.1 kWh/100 km');
      expect(kmFormatter.formatTemperature(21.4), '21 °C');
    });

    test('formats miles/fahrenheit values with conversion and rounding', () {
      expect(miFormatter.formatDistance(12.4), '7.7 mi');
      expect(miFormatter.formatSpeed(35), '22 mph');
      expect(miFormatter.formatEfficiency(17.1), '27.5 kWh/100 mi');
      expect(miFormatter.formatTemperature(21), '70 °F');
      expect(miFormatter.convertDistance(100), closeTo(62.137, 0.01));
    });
  });
}
