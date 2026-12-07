import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/auth_session.dart';
import '../domain/user_summary.dart';

/// Abstract contract for authentication and session management.
abstract class AuthRepository {
  /// Authenticates using identifier (email) and password.
  /// Saves access and refresh tokens locally on success according to [rememberMe].
  Future<AuthSession> login(
    String identifier,
    String password, {
    bool rememberMe = true,
  });

  /// Registers a new user account.
  /// Saves access and refresh tokens locally on success according to [rememberMe].
  Future<AuthSession> register(
    String name,
    String email,
    String password, {
    bool rememberMe = true,
  });

  /// Fetches current user profile from GET /auth/me.
  Future<UserSummary> currentUser({String? accessToken});

  /// Best-effort logout with POST /auth/logout.
  /// Always clears local tokens regardless of network outcome.
  Future<void> logout();
}

/// Production implementation of [AuthRepository] backed by [ApiClient] and [TokenStorage].
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({required this.apiClient, required this.tokenStorage});

  final ApiClient apiClient;
  final TokenStorage tokenStorage;

  @override
  Future<AuthSession> login(
    String identifier,
    String password, {
    bool rememberMe = true,
  }) async {
    // Identifier is trimmed; password must not be trimmed
    final trimmedIdentifier = identifier.trim();

    final tokenData = await apiClient.post<Map<String, dynamic>>(
      '/auth/login',
      body: {
        'email': trimmedIdentifier,
        'identifier': trimmedIdentifier,
        'password': password,
      },
      parse: _expectJsonMap,
    );

    final accessToken =
        (tokenData['access_token'] ?? tokenData['accessToken']) as String?;
    final refreshToken =
        (tokenData['refresh_token'] ?? tokenData['refreshToken']) as String?;

    if (accessToken == null || refreshToken == null) {
      throw const FormatException('Missing required tokens in login response');
    }

    return _buildAndPersistSession(
      tokenData,
      accessToken: accessToken,
      refreshToken: refreshToken,
      rememberMe: rememberMe,
    );
  }

  @override
  Future<AuthSession> register(
    String name,
    String email,
    String password, {
    bool rememberMe = true,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();

    final resp = await apiClient.post<Map<String, dynamic>>(
      '/auth/register',
      body: {
        'full_name': trimmedName,
        'name': trimmedName,
        'email': trimmedEmail,
        'password': password,
        'confirm_password': password,
      },
      parse: _expectJsonMap,
    );

    final accessToken =
        (resp['access_token'] ?? resp['accessToken']) as String?;
    final refreshToken =
        (resp['refresh_token'] ?? resp['refreshToken']) as String?;

    if (accessToken != null && refreshToken != null) {
      return _buildAndPersistSession(
        resp,
        accessToken: accessToken,
        refreshToken: refreshToken,
        rememberMe: rememberMe,
      );
    }

    // Backend returns UserResponse without tokens: establish session via login
    return await login(trimmedEmail, password, rememberMe: rememberMe);
  }

  Map<String, dynamic> _expectJsonMap(dynamic json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON map for AuthTokens');
    }
    return json;
  }

  Future<AuthSession> _buildAndPersistSession(
    Map<String, dynamic> data, {
    required String accessToken,
    required String refreshToken,
    required bool rememberMe,
  }) async {
    final expiresIn =
        ((data['expires_in'] ?? data['expiresIn']) as num?)?.toInt() ?? 900;
    final tokenType =
        (data['token_type'] ?? data['tokenType']) as String? ?? 'Bearer';

    final user = data['user'] is Map<String, dynamic>
        ? UserSummary.fromJson(data['user'] as Map<String, dynamic>)
        : await currentUser(accessToken: accessToken);

    await tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      persist: rememberMe,
    );

    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresIn: expiresIn,
      tokenType: tokenType,
      user: user,
    );
  }

  @override
  Future<UserSummary> currentUser({String? accessToken}) async {
    final headers = accessToken != null
        ? {'Authorization': 'Bearer $accessToken'}
        : null;
    return apiClient.get<UserSummary>(
      '/auth/me',
      headers: headers,
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for UserProfile');
        }
        return UserSummary.fromJson(json);
      },
    );
  }

  @override
  Future<void> logout() async {
    try {
      final refreshToken = await tokenStorage.getRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await apiClient.post<void>(
          '/auth/logout',
          body: {'refresh_token': refreshToken, 'refreshToken': refreshToken},
          parse: (_) {},
        );
      }
    } catch (_) {
      // Best-effort remote logout; ignore network/HTTP errors
    } finally {
      // Local tokens are ALWAYS cleared
      await tokenStorage.clearTokens();
    }
  }
}

/// Provider for [AuthRepository]. Overridable in tests.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  final storage = ref.watch(tokenStorageProvider);
  return ApiAuthRepository(apiClient: client, tokenStorage: storage);
});
