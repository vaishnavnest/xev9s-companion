import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Exception thrown when secure token persistence fails on mobile platforms.
/// Never includes token values in its message or [toString] output.
class TokenStorageException implements Exception {
  const TokenStorageException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'TokenStorageException: $message';
}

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
  }) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final SharedPreferences? prefs;
  final bool isWeb;
  final void Function(Object error, StackTrace stackTrace, String operation)?
  onError;

  static const _accessTokenKey = 'xev9s_access_token';
  static const _refreshTokenKey = 'xev9s_refresh_token';

  bool _persistTokens = true;
  String? _inMemoryAccessToken;
  String? _inMemoryRefreshToken;

  void _reportError(Object error, StackTrace stackTrace, String operation) {
    if (onError != null) {
      onError!(error, stackTrace, operation);
      return;
    }
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'token_storage',
        context: ErrorDescription('during secure token $operation'),
      ),
    );
  }

  Future<String?> _readPersisted(String key) async {
    if (isWeb) {
      if (prefs != null) {
        return prefs!.getString(key);
      }
      try {
        return await _storage.read(key: key);
      } catch (e, st) {
        _reportError(e, st, 'web_read');
        return null;
      }
    }

    // Mobile (Android / iOS): secure storage only, never fall back to prefs.
    try {
      return await _storage.read(key: key);
    } catch (e, st) {
      _reportError(e, st, 'read');
      return null;
    }
  }

  Future<void> _writePersisted(String key, String value) async {
    if (isWeb) {
      if (prefs != null) {
        await prefs!.setString(key, value);
        return;
      }
      try {
        await _storage.write(key: key, value: value);
      } catch (e, st) {
        _reportError(e, st, 'web_write');
      }
      return;
    }

    // Mobile (Android / iOS): secure storage only, never downgrade to prefs.
    try {
      await _storage.write(key: key, value: value);
    } catch (e, st) {
      _reportError(e, st, 'write');
      throw TokenStorageException(
        'Failed to securely store authentication token.',
        e,
      );
    }
  }

  Future<void> _deletePersisted() async {
    if (isWeb) {
      if (prefs != null) {
        await Future.wait([
          prefs!.remove(_accessTokenKey),
          prefs!.remove(_refreshTokenKey),
        ]);
        return;
      }
      try {
        await Future.wait([
          _storage.delete(key: _accessTokenKey),
          _storage.delete(key: _refreshTokenKey),
        ]);
      } catch (e, st) {
        _reportError(e, st, 'web_delete');
      }
      return;
    }

    try {
      await Future.wait([
        _storage.delete(key: _accessTokenKey),
        _storage.delete(key: _refreshTokenKey),
      ]);
    } catch (e, st) {
      _reportError(e, st, 'delete');
    }

    // Scrub any legacy plaintext entries from SharedPreferences if present.
    if (prefs != null) {
      try {
        await Future.wait([
          prefs!.remove(_accessTokenKey),
          prefs!.remove(_refreshTokenKey),
        ]);
      } catch (e, st) {
        _reportError(e, st, 'legacy_cleanup');
      }
    }
  }

  @override
  Future<String?> getAccessToken() async {
    if (_inMemoryAccessToken != null) {
      return _inMemoryAccessToken;
    }
    if (!_persistTokens) {
      return null;
    }
    final value = await _readPersisted(_accessTokenKey);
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
    await _writePersisted(_accessTokenKey, token);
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
    final value = await _readPersisted(_refreshTokenKey);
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
    await _writePersisted(_refreshTokenKey, token);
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
      await _deletePersisted();
      return;
    }

    try {
      await Future.wait([
        _writePersisted(_accessTokenKey, accessToken),
        _writePersisted(_refreshTokenKey, refreshToken),
      ]);
      _inMemoryAccessToken = accessToken;
      _inMemoryRefreshToken = refreshToken;
    } catch (_) {
      _inMemoryAccessToken = null;
      _inMemoryRefreshToken = null;
      await _deletePersisted();
      rethrow;
    }
  }

  @override
  Future<void> clearTokens() async {
    _inMemoryAccessToken = null;
    _inMemoryRefreshToken = null;
    _persistTokens = true;
    await _deletePersisted();
  }
}
