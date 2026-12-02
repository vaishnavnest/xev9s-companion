import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../domain/user_profile.dart';

/// Repository for reading and updating the authenticated user's profile.
abstract class ProfileRepository {
  Future<UserProfile> getProfile();
  Future<UserProfile> updateName(String name);
}

/// API-backed [ProfileRepository] using `GET /users/me` and `PATCH /users/me`.
/// Never logs request or response bodies.
class ApiProfileRepository implements ProfileRepository {
  ApiProfileRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<UserProfile> getProfile() {
    return apiClient.get<UserProfile>(
      '/users/me',
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for UserProfile');
        }
        return UserProfile.fromJson(json);
      },
    );
  }

  @override
  Future<UserProfile> updateName(String name) {
    return apiClient.patch<UserProfile>(
      '/users/me',
      body: {'name': name.trim()},
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for UserProfile');
        }
        return UserProfile.fromJson(json);
      },
    );
  }
}

/// Overridable provider for [ProfileRepository].
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ApiProfileRepository(apiClient: ref.watch(apiClientProvider));
});
