import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/utils/unit_conversion.dart';

void main() {
  group('unit_conversion', () {
    test('kmToMiles and milesToKm known values and round-trip', () {
      expect(kmToMiles(100.0), closeTo(62.1371, 0.001));
      expect(milesToKm(62.1371), closeTo(100.0, 0.001));
      expect(milesToKm(kmToMiles(42.5)), closeTo(42.5, 1e-9));
      expect(kmToMiles(0.0), 0.0);
    });

    test('kmhToMph and mphToKmh', () {
      expect(kmhToMph(100.0), closeTo(62.1371, 0.001));
      expect(mphToKmh(60.0), closeTo(96.5606, 0.001));
      expect(mphToKmh(kmhToMph(80.0)), closeTo(80.0, 1e-9));
    });

    test('kwhPer100KmToKwhPer100Miles converts 17.1 to ~27.5', () {
      expect(kwhPer100KmToKwhPer100Miles(17.1), closeTo(27.5198, 0.001));
    });

    test('celsiusToFahrenheit and fahrenheitToCelsius', () {
      expect(celsiusToFahrenheit(0), 32);
      expect(celsiusToFahrenheit(100), 212);
      expect(celsiusToFahrenheit(-40), -40);
      expect(fahrenheitToCelsius(32), 0);
      expect(fahrenheitToCelsius(212), 100);
      expect(fahrenheitToCelsius(-40), -40);
    });
  });
}
