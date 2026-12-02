import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../domain/preferences.dart';

/// Repository for reading and replacing user preferences.
abstract class PreferencesRepository {
  Future<Preferences> getPreferences();
  Future<Preferences> savePreferences(Preferences preferences);
}

/// API-backed [PreferencesRepository] using `GET /users/me/preferences` and
/// `PUT /users/me/preferences`. Never logs request or response bodies.
class ApiPreferencesRepository implements PreferencesRepository {
  ApiPreferencesRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<Preferences> getPreferences() {
    return apiClient.get<Preferences>(
      '/users/me/preferences',
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for Preferences');
        }
        return Preferences.fromJson(json);
      },
    );
  }

  @override
  Future<Preferences> savePreferences(Preferences preferences) {
    return apiClient.put<Preferences>(
      '/users/me/preferences',
      body: preferences.toJson(),
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for Preferences');
        }
        return Preferences.fromJson(json);
      },
    );
  }
}

/// Overridable provider for [PreferencesRepository].
final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  return ApiPreferencesRepository(apiClient: ref.watch(apiClientProvider));
});
