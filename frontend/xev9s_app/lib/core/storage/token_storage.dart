import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'token_persistence.dart';

export 'token_persistence.dart' show TokenStorageException;

/// Abstract interface for storing authentication tokens securely.
/// Allows unit and widget tests to inject in-memory fakes.
abstract class TokenStorage {
  Future<String?> getAccessToken();
  Future<void> saveAccessToken(String token);

  Future<String?> getRefreshToken();
  Future<void> saveRefreshToken(String token);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    bool? persist,
  });

  Future<void> clearTokens();
}

/// Production implementation backed by [FlutterSecureStorage] on mobile
/// (Keystore/Keychain) and [SharedPreferences] (`window.localStorage`) on Web.
///
/// Supports both persistent sessions (Remember Me checked) and in-memory-only
/// sessions (Remember Me unchecked).
///
/// Security notes:
/// - On Android/iOS, [FlutterSecureStorage] is the ONLY persistent store.
///   Plaintext [SharedPreferences] is never written to or read from on mobile.
///   If secure storage fails on mobile, the error is reported safely and
///   never downgraded to plaintext storage.
/// - On Web, [SharedPreferences] (`window.localStorage`) is used because
///   SubtleCrypto in [FlutterSecureStorage] can fail on non-HTTPS origins,
///   incognito mode, or restricted browser sandboxes. As `localStorage` is
///   readable by same-origin scripts, Web deployments must enforce strict CSP
///   and XSS protections.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({
    FlutterSecureStorage? storage,
    this.prefs,
    this.isWeb = kIsWeb,
    this.onError,
  }) : _persistence = TokenPersistence(
         storage: storage ?? const FlutterSecureStorage(),
         prefs: prefs,
         isWeb: isWeb,
         onError: onError,
       );

  final SharedPreferences? prefs;
  final bool isWeb;
  final void Function(Object error, StackTrace stackTrace, String operation)?
  onError;
  final TokenPersistence _persistence;

  static const _accessTokenKey = 'xev9s_access_token';
  static const _refreshTokenKey = 'xev9s_refresh_token';
  static const _tokenKeys = [_accessTokenKey, _refreshTokenKey];

  bool _persistTokens = true;
  String? _inMemoryAccessToken;
  String? _inMemoryRefreshToken;

  @override
  Future<String?> getAccessToken() async {
    if (_inMemoryAccessToken != null) {
      return _inMemoryAccessToken;
    }
    if (!_persistTokens) {
      return null;
    }
    final value = await _persistence.read(_accessTokenKey);
    if (value != null) {
      _inMemoryAccessToken = value;
    }
    return value;
  }

  @override
  Future<void> saveAccessToken(String token) async {
    if (!_persistTokens) {
      _inMemoryAccessToken = token;
      return;
    }
    await _persistence.write(_accessTokenKey, token);
    _inMemoryAccessToken = token;
  }

  @override
  Future<String?> getRefreshToken() async {
    if (_inMemoryRefreshToken != null) {
      return _inMemoryRefreshToken;
    }
    if (!_persistTokens) {
      return null;
    }
    final value = await _persistence.read(_refreshTokenKey);
    if (value != null) {
      _inMemoryRefreshToken = value;
    }
    return value;
  }

  @override
  Future<void> saveRefreshToken(String token) async {
    if (!_persistTokens) {
      _inMemoryRefreshToken = token;
      return;
    }
    await _persistence.write(_refreshTokenKey, token);
    _inMemoryRefreshToken = token;
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    bool? persist,
  }) async {
    if (persist != null) {
      _persistTokens = persist;
    }

    if (!_persistTokens) {
      _inMemoryAccessToken = accessToken;
      _inMemoryRefreshToken = refreshToken;
      await _persistence.deleteKeys(_tokenKeys);
      return;
    }

    try {
      await Future.wait([
        _persistence.write(_accessTokenKey, accessToken),
        _persistence.write(_refreshTokenKey, refreshToken),
      ]);
      _inMemoryAccessToken = accessToken;
      _inMemoryRefreshToken = refreshToken;
    } catch (_) {
      _inMemoryAccessToken = null;
      _inMemoryRefreshToken = null;
      await _persistence.deleteKeys(_tokenKeys);
      rethrow;
    }
  }

  @override
  Future<void> clearTokens() async {
    _inMemoryAccessToken = null;
    _inMemoryRefreshToken = null;
    _persistTokens = true;
    await _persistence.deleteKeys(_tokenKeys);
  }
}
