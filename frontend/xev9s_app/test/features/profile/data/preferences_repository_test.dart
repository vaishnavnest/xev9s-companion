import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/features/profile/data/preferences_repository.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ApiClient _clientWith(_StubAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:4012'))
    ..httpClientAdapter = adapter;
  return ApiClient(dio: dio);
}

void main() {
  test('ApiPreferencesRepository getPreferences parses Preferences', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'notifications': {'lowBatteryThresholdPercent': 15},
          'units': {'distance': 'KM', 'temperature': 'CELSIUS'},
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );

    final repo = ApiPreferencesRepository(apiClient: _clientWith(adapter));
    final prefs = await repo.getPreferences();

    expect(adapter.lastRequest?.method, 'GET');
    expect(adapter.lastRequest?.path, '/users/me/preferences');
    expect(prefs.units.distance, DistanceUnit.km);
    expect(prefs.notifications.lowBatteryThresholdPercent, 15);
  });

  test('ApiPreferencesRepository savePreferences sends PUT and parses Preferences', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'notifications': {'lowBatteryThresholdPercent': 20},
          'units': {'distance': 'MILES', 'temperature': 'FAHRENHEIT'},
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );

    final repo = ApiPreferencesRepository(apiClient: _clientWith(adapter));
    final input = Preferences(
      notifications: NotificationPreferences.defaults().copyWith(
        lowBatteryThresholdPercent: 20,
      ),
      units: const UnitPreferences(
        distance: DistanceUnit.miles,
        temperature: TemperatureUnit.fahrenheit,
      ),
    );
    final saved = await repo.savePreferences(input);

    expect(adapter.lastRequest?.method, 'PUT');
    expect(adapter.lastRequest?.path, '/users/me/preferences');
    expect(saved.units.distance, DistanceUnit.miles);
    expect(saved.units.temperature, TemperatureUnit.fahrenheit);
  });
}
