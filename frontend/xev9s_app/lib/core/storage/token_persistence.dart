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

/// Platform-specific persistence helper used by `SecureTokenStorage`.
class TokenPersistence {
  const TokenPersistence({
    required this.storage,
    required this.prefs,
    required this.isWeb,
    required this.onError,
  });

  final FlutterSecureStorage storage;
  final SharedPreferences? prefs;
  final bool isWeb;
  final void Function(Object error, StackTrace stackTrace, String operation)?
  onError;

  void reportError(Object error, StackTrace stackTrace, String operation) {
    if (onError != null) {
      onError!(error, stackTrace, operation);
      return;
    }
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'tokenstorage',
        context: ErrorDescription('during secure token $operation'),
      ),
    );
  }

  Future<String?> read(String key) async {
    if (isWeb) {
      if (prefs != null) {
        return prefs!.getString(key);
      }
      try {
        return await storage.read(key: key);
      } catch (e, st) {
        reportError(e, st, 'web_read');
        return null;
      }
    }

    // Mobile (Android / iOS): secure storage only, never fall back to prefs.
    try {
      return await storage.read(key: key);
    } catch (e, st) {
      reportError(e, st, 'read');
      return null;
    }
  }

  Future<void> write(String key, String value) async {
    if (isWeb) {
      if (prefs != null) {
        await prefs!.setString(key, value);
        return;
      }
      try {
        await storage.write(key: key, value: value);
      } catch (e, st) {
        reportError(e, st, 'web_write');
      }
      return;
    }

    // Mobile (Android / iOS): secure storage only, never downgrade to prefs.
    try {
      await storage.write(key: key, value: value);
    } catch (e, st) {
      reportError(e, st, 'write');
      throw TokenStorageException(
        'Failed to securely store authentication token.',
        e,
      );
    }
  }

  Future<void> deleteKeys(List<String> keys) async {
    if (isWeb) {
      if (prefs != null) {
        await Future.wait(keys.map(prefs!.remove));
        return;
      }
      try {
        await Future.wait(keys.map((k) => storage.delete(key: k)));
      } catch (e, st) {
        reportError(e, st, 'web_delete');
      }
      return;
    }

    try {
      await Future.wait(keys.map((k) => storage.delete(key: k)));
    } catch (e, st) {
      reportError(e, st, 'delete');
    }

    // Scrub any legacy plaintext entries from SharedPreferences if present.
    if (prefs != null) {
      try {
        await Future.wait(keys.map(prefs!.remove));
      } catch (e, st) {
        reportError(e, st, 'legacy_cleanup');
      }
    }
  }
}
