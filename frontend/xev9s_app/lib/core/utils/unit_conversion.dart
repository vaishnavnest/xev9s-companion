import '../constants/app_constants.dart';

/// Pure unit conversion functions. All internal models store metric (km, km/h, °C);
/// conversions happen strictly at display time.

double kmToMiles(double km) => km / AppConstants.kmPerMile;

double milesToKm(double miles) => miles * AppConstants.kmPerMile;

double kmhToMph(double kmh) => kmh / AppConstants.kmPerMile;

double mphToKmh(double mph) => mph * AppConstants.kmPerMile;

/// Converts consumption in kWh/100 km to kWh/100 mi.
double kwhPer100KmToKwhPer100Miles(double kwhPer100Km) =>
    kwhPer100Km * AppConstants.kmPerMile;

double celsiusToFahrenheit(double celsius) => (celsius * 9.0 / 5.0) + 32.0;

double fahrenheitToCelsius(double fahrenheit) =>
    (fahrenheit - 32.0) * 5.0 / 9.0;
