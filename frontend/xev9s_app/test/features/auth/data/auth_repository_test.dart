import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/core/storage/token_storage.dart';
import 'package:xev9s_app/features/auth/data/auth_repository.dart';

class FakeTokenStorage implements TokenStorage {
  String? accessToken;
  String? refreshToken;
  bool? lastPersist;
  bool cleared = false;

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<void> saveAccessToken(String token) async => accessToken = token;

  @override
  Future<void> saveRefreshToken(String token) async => refreshToken = token;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    bool? persist,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
    lastPersist = persist;
  }

  @override
  Future<void> clearTokens() async {
    accessToken = null;
    refreshToken = null;
    cleared = true;
  }
}

class FakeApiClient extends ApiClient {
  FakeApiClient({this.handler}) : super(baseUrl: 'http://test.local');

  final Future<dynamic> Function(String path, dynamic body)? handler;

  String? lastPath;
  dynamic lastBody;

  @override
  Future<T> post<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    lastPath = path;
    lastBody = body;
    if (handler != null) {
      final res = await handler!(path, body);
      return parse(res);
    }
    return parse(null);
  }

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    lastPath = path;
    if (handler != null) {
      final res = await handler!(path, query);
      return parse(res);
    }
    return parse(null);
  }
}

void main() {
  group('AuthRepository', () {
    test(
      'login trims identifier, preserves password, and saves tokens',
      () async {
        final storage = FakeTokenStorage();
        final client = FakeApiClient(
          handler: (path, body) async {
            expect(path, equals('/auth/login'));
            expect(body['email'], equals('owner@example.com'));
            expect(
              body['password'],
              equals('  secret123  '),
            ); // preserved untrimmed

            return {
              'access_token': 'acc_1',
              'refresh_token': 'ref_1',
              'expires_in': 900,
              'token_type': 'Bearer',
              'user': {
                'id': 'u1',
                'full_name': 'Owner',
                'email': 'owner@example.com',
              },
            };
          },
        );

        final repo = ApiAuthRepository(
          apiClient: client,
          tokenStorage: storage,
        );
        final session = await repo.login(
          '  owner@example.com  ',
          '  secret123  ',
        );

        expect(session.accessToken, equals('acc_1'));
        expect(storage.accessToken, equals('acc_1'));
        expect(storage.refreshToken, equals('ref_1'));
      },
    );

    test(
      'register trims name and email, preserves password, and saves tokens',
      () async {
        final storage = FakeTokenStorage();
        final client = FakeApiClient(
          handler: (path, body) async {
            expect(path, equals('/auth/register'));
            expect(body['full_name'], equals('Aarav Sharma'));
            expect(body['email'], equals('aarav@example.com'));
            expect(body['password'], equals('Pass1234'));

            return {
              'access_token': 'acc_reg',
              'refresh_token': 'ref_reg',
              'expires_in': 900,
              'token_type': 'Bearer',
              'user': {
                'id': 'u2',
                'full_name': 'Aarav Sharma',
                'email': 'aarav@example.com',
              },
            };
          },
        );

        final repo = ApiAuthRepository(
          apiClient: client,
          tokenStorage: storage,
        );
        final session = await repo.register(
          '  Aarav Sharma  ',
          '  aarav@example.com  ',
          'Pass1234',
        );

        expect(session.accessToken, equals('acc_reg'));
        expect(storage.accessToken, equals('acc_reg'));
        expect(storage.refreshToken, equals('ref_reg'));
      },
    );

    test('currentUser calls GET /auth/me and parses UserSummary', () async {
      final storage = FakeTokenStorage();
      final client = FakeApiClient(
        handler: (path, _) async {
          expect(path, equals('/auth/me'));
          return {
            'id': 'usr_me',
            'full_name': 'Current User',
            'email': 'me@example.com',
          };
        },
      );

      final repo = ApiAuthRepository(apiClient: client, tokenStorage: storage);
      final user = await repo.currentUser();

      expect(user.userId, equals('usr_me'));
      expect(user.name, equals('Current User'));
      expect(user.email, equals('me@example.com'));
    });

    test(
      'logout calls POST /auth/logout and clears tokens even if call throws',
      () async {
        final storage = FakeTokenStorage()
          ..accessToken = 'to_clear'
          ..refreshToken = 'ref_clear';

        final client = FakeApiClient(
          handler: (path, body) async {
            throw const AppError(
              code: ApiErrorCode.internalError,
              message: 'Server error',
            );
          },
        );

        final repo = ApiAuthRepository(
          apiClient: client,
          tokenStorage: storage,
        );
        await repo.logout();

        expect(storage.cleared, isTrue);
        expect(storage.accessToken, isNull);
        expect(storage.refreshToken, isNull);
      },
    );

    test(
      'login passes rememberMe=false as persist=false to TokenStorage',
      () async {
        final storage = FakeTokenStorage();
        final client = FakeApiClient(
          handler: (path, body) async => {
            'access_token': 'acc_mem',
            'refresh_token': 'ref_mem',
            'user': {
              'id': 'u1',
              'full_name': 'Owner',
              'email': 'owner@example.com',
            },
          },
        );

        final repo = ApiAuthRepository(
          apiClient: client,
          tokenStorage: storage,
        );
        await repo.login('owner@example.com', 'secret123', rememberMe: false);

        expect(storage.lastPersist, isFalse);
        expect(storage.accessToken, equals('acc_mem'));
      },
    );

    test(
      'login failure during currentUser fetch does not leave stale tokens',
      () async {
        final storage = FakeTokenStorage();
        final client = FakeApiClient(
          handler: (path, body) async {
            if (path == '/auth/login') {
              return {'access_token': 'acc_temp', 'refresh_token': 'ref_temp'};
            }
            throw const AppError(
              code: ApiErrorCode.internalError,
              message: 'Profile fetch failed',
            );
          },
        );

        final repo = ApiAuthRepository(
          apiClient: client,
          tokenStorage: storage,
        );
        await expectLater(
          repo.login('owner@example.com', 'secret123'),
          throwsA(isA<AppError>()),
        );

        expect(storage.accessToken, isNull);
        expect(storage.refreshToken, isNull);
      },
    );

    test('login passes rememberMe=false as persist=false to TokenStorage', () async {
      final storage = FakeTokenStorage();
      final client = FakeApiClient(
        handler: (path, body) async => {
          'access_token': 'acc_mem',
          'refresh_token': 'ref_mem',
          'user': {
            'id': 'u1',
            'full_name': 'Owner',
            'email': 'owner@example.com',
          },
        },
      );

      final repo = ApiAuthRepository(apiClient: client, tokenStorage: storage);
      await repo.login('owner@example.com', 'secret123', rememberMe: false);

      expect(storage.lastPersist, isFalse);
      expect(storage.accessToken, equals('acc_mem'));
    });

    test('login failure during currentUser fetch does not leave stale tokens', () async {
      final storage = FakeTokenStorage();
      final client = FakeApiClient(
        handler: (path, body) async {
          if (path == '/auth/login') {
            return {
              'access_token': 'acc_temp',
              'refresh_token': 'ref_temp',
            };
          }
          throw const AppError(
            code: ApiErrorCode.internalError,
            message: 'Profile fetch failed',
          );
        },
      );

      final repo = ApiAuthRepository(apiClient: client, tokenStorage: storage);
      await expectLater(
        repo.login('owner@example.com', 'secret123'),
        throwsA(isA<AppError>()),
      );

      expect(storage.accessToken, isNull);
      expect(storage.refreshToken, isNull);
    });
  });
}
