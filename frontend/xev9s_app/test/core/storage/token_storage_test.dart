import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/storage/token_storage.dart';

class InMemoryTokenStorage implements TokenStorage {
  String? _accessToken;
  String? _refreshToken;

  @override
  Future<String?> getAccessToken() async => _accessToken;

  @override
  Future<void> saveAccessToken(String token) async {
    _accessToken = token;
  }

  @override
  Future<String?> getRefreshToken() async => _refreshToken;

  @override
  Future<void> saveRefreshToken(String token) async {
    _refreshToken = token;
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    bool? persist,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
  }
}

class FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  bool throwOnRead = false;
  bool throwOnWrite = false;
  bool throwOnDelete = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw Exception('Keystore read failure');
    }
    return data[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnWrite) {
      throw Exception('Keystore write failure');
    }
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnDelete) {
      throw Exception('Keystore delete failure');
    }
    data.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TokenStorage interface', () {
    late TokenStorage storage;

    setUp(() {
      storage = InMemoryTokenStorage();
    });

    test('stores and clears access and refresh tokens', () async {
      expect(await storage.getAccessToken(), isNull);
      expect(await storage.getRefreshToken(), isNull);

      await storage.saveTokens(
        accessToken: 'access_123',
        refreshToken: 'refresh_456',
      );

      expect(await storage.getAccessToken(), equals('access_123'));
      expect(await storage.getRefreshToken(), equals('refresh_456'));

      await storage.clearTokens();

      expect(await storage.getAccessToken(), isNull);
      expect(await storage.getRefreshToken(), isNull);
    });
  });

  group('SecureTokenStorage - Mobile (Android/iOS)', () {
    late FakeFlutterSecureStorage secureStorage;
    late SharedPreferences prefs;

    setUp(() async {
      secureStorage = FakeFlutterSecureStorage();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    test('persistent session writes only to FlutterSecureStorage and never to SharedPreferences', () async {
      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );

      await storage.saveTokens(
        accessToken: 'sec_acc',
        refreshToken: 'sec_ref',
        persist: true,
      );

      expect(secureStorage.data['xev9s_access_token'], equals('sec_acc'));
      expect(secureStorage.data['xev9s_refresh_token'], equals('sec_ref'));
      expect(prefs.getString('xev9s_access_token'), isNull);
      expect(prefs.getString('xev9s_refresh_token'), isNull);

      // Fresh instance simulates app restart and restores from secure storage.
      final restarted = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );
      expect(await restarted.getAccessToken(), equals('sec_acc'));
      expect(await restarted.getRefreshToken(), equals('sec_ref'));
    });

    test('non-persistent session keeps tokens in memory only and does not restore on restart', () async {
      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );

      await storage.saveTokens(
        accessToken: 'mem_acc',
        refreshToken: 'mem_ref',
        persist: false,
      );

      expect(await storage.getAccessToken(), equals('mem_acc'));
      expect(await storage.getRefreshToken(), equals('mem_ref'));
      expect(secureStorage.data, isEmpty);
      expect(prefs.getString('xev9s_access_token'), isNull);

      // Token refresh without explicit persist keeps tokens in memory only.
      await storage.saveTokens(
        accessToken: 'mem_acc_2',
        refreshToken: 'mem_ref_2',
      );
      expect(await storage.getAccessToken(), equals('mem_acc_2'));
      expect(secureStorage.data, isEmpty);

      // Fresh instance simulates app restart.
      final restarted = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );
      expect(await restarted.getAccessToken(), isNull);
      expect(await restarted.getRefreshToken(), isNull);
    });

    test('switching from persistent to non-persistent clears previously persisted tokens', () async {
      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );

      await storage.saveTokens(
        accessToken: 'old_acc',
        refreshToken: 'old_ref',
        persist: true,
      );
      expect(secureStorage.data['xev9s_access_token'], equals('old_acc'));

      await storage.saveTokens(
        accessToken: 'new_mem_acc',
        refreshToken: 'new_mem_ref',
        persist: false,
      );

      expect(secureStorage.data, isEmpty);
      expect(await storage.getAccessToken(), equals('new_mem_acc'));

      final restarted = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );
      expect(await restarted.getAccessToken(), isNull);
    });

    test(
      'switching from non-persistent to persistent persists tokens',
      () async {
        final storage = SecureTokenStorage(
          storage: secureStorage,
          prefs: prefs,
          isWeb: false,
        );

        await storage.saveTokens(
          accessToken: 'mem_acc',
          refreshToken: 'mem_ref',
          persist: false,
        );
        expect(secureStorage.data, isEmpty);

        await storage.saveTokens(
          accessToken: 'persisted_acc',
          refreshToken: 'persisted_ref',
          persist: true,
        );
        expect(
          secureStorage.data['xev9s_access_token'],
          equals('persisted_acc'),
        );
        expect(
          secureStorage.data['xev9s_refresh_token'],
          equals('persisted_ref'),
        );
      },
    );

    test('mobile reads never fall back to SharedPreferences even if legacy keys exist', () async {
      await prefs.setString('xev9s_access_token', 'legacy_plain_acc');
      await prefs.setString('xev9s_refresh_token', 'legacy_plain_ref');

      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
      );

      expect(await storage.getAccessToken(), isNull);
      expect(await storage.getRefreshToken(), isNull);
    });

    test('secure storage write failure throws TokenStorageException and never falls back to SharedPreferences', () async {
      secureStorage.throwOnWrite = true;
      final reportedOps = <String>[];

      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
        onError: (err, _, op) {
          reportedOps.add(op);
        },
      );

      await expectLater(
        storage.saveTokens(
          accessToken: 'secret_access_token_value',
          refreshToken: 'secret_refresh_token_value',
          persist: true,
        ),
        throwsA(
          isA<TokenStorageException>().having(
            (e) => e.toString(),
            'toString',
            allOf(
              isNot(contains('secret_access_token_value')),
              isNot(contains('secret_refresh_token_value')),
            ),
          ),
        ),
      );

      expect(reportedOps, contains('write'));
      expect(prefs.getString('xev9s_access_token'), isNull);
      expect(prefs.getString('xev9s_refresh_token'), isNull);
      expect(await storage.getAccessToken(), isNull);
    });

    test('secure storage read failure returns null safely without falling back to SharedPreferences', () async {
      await prefs.setString('xev9s_access_token', 'legacy_plain_acc');
      secureStorage.throwOnRead = true;
      final reportedOps = <String>[];

      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
        onError: (_, _, op) => reportedOps.add(op),
      );

      expect(await storage.getAccessToken(), isNull);
      expect(await storage.getRefreshToken(), isNull);
      expect(reportedOps, containsAll(['read']));
    });

    test('clearTokens deletes secure storage tokens and handles delete failures safely', () async {
      final reportedOps = <String>[];
      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: false,
        onError: (_, _, op) => reportedOps.add(op),
      );

      await storage.saveTokens(
        accessToken: 'acc',
        refreshToken: 'ref',
        persist: true,
      );
      await storage.clearTokens();
      expect(secureStorage.data, isEmpty);
      expect(await storage.getAccessToken(), isNull);

      // Delete failure is reported safely without throwing.
      secureStorage.throwOnDelete = true;
      await storage.clearTokens();
      expect(reportedOps, contains('delete'));
    });
  });

  group('SecureTokenStorage - Web', () {
    late FakeFlutterSecureStorage secureStorage;
    late SharedPreferences prefs;

    setUp(() async {
      secureStorage = FakeFlutterSecureStorage();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    test(
      'uses SharedPreferences for persistent tokens and clears on clearTokens',
      () async {
        final storage = SecureTokenStorage(
          storage: secureStorage,
          prefs: prefs,
          isWeb: true,
        );

        await storage.saveTokens(
          accessToken: 'web_acc',
          refreshToken: 'web_ref',
          persist: true,
        );

        expect(prefs.getString('xev9s_access_token'), equals('web_acc'));
        expect(prefs.getString('xev9s_refresh_token'), equals('web_ref'));
        expect(secureStorage.data, isEmpty);

        final restarted = SecureTokenStorage(
          storage: secureStorage,
          prefs: prefs,
          isWeb: true,
        );
        expect(await restarted.getAccessToken(), equals('web_acc'));
        expect(await restarted.getRefreshToken(), equals('web_ref'));

        await restarted.clearTokens();
        expect(prefs.getString('xev9s_access_token'), isNull);
        expect(prefs.getString('xev9s_refresh_token'), isNull);
      },
    );

    test('non-persistent session on Web keeps tokens in memory only', () async {
      final storage = SecureTokenStorage(
        storage: secureStorage,
        prefs: prefs,
        isWeb: true,
      );

      await storage.saveTokens(
        accessToken: 'web_mem_acc',
        refreshToken: 'web_mem_ref',
        persist: false,
      );

      expect(await storage.getAccessToken(), equals('web_mem_acc'));
      expect(prefs.getString('xev9s_access_token'), isNull);
    });
  });
}
