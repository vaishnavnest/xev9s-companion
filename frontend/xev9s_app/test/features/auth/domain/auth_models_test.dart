import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/auth/domain/auth_session.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';

void main() {
  group('UserSummary', () {
    test('fromJson parses complete valid JSON', () {
      final json = {
        'id': 'usr_001',
        'full_name': 'Aarav Sharma',
        'email': 'aarav@example.com',
      };

      final user = UserSummary.fromJson(json);

      expect(user.userId, equals('usr_001'));
      expect(user.name, equals('Aarav Sharma'));
      expect(user.email, equals('aarav@example.com'));
      expect(user.toJson(), equals(json));
    });

    test('fromJson throws FormatException on missing required fields', () {
      expect(
        () => UserSummary.fromJson({'full_name': 'Test', 'email': 't@example.com'}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UserSummary.fromJson({'id': 'u1', 'email': 't@example.com'}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UserSummary.fromJson({'id': 'u1', 'full_name': 'Test'}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('AuthSession', () {
    test('fromJson parses complete valid JSON', () {
      final json = {
        'access_token': 'access_123',
        'refresh_token': 'refresh_456',
        'expires_in': 900,
        'token_type': 'Bearer',
        'user': {
          'id': 'usr_001',
          'full_name': 'Aarav',
          'email': 'aarav@example.com',
        },
      };

      final session = AuthSession.fromJson(json);

      expect(session.accessToken, equals('access_123'));
      expect(session.refreshToken, equals('refresh_456'));
      expect(session.expiresIn, equals(900));
      expect(session.tokenType, equals('Bearer'));
      expect(session.user.userId, equals('usr_001'));
      expect(session.toJson(), equals(json));
    });

    test('fromJson throws FormatException on missing required tokens or user', () {
      expect(
        () => AuthSession.fromJson({
          'refresh_token': 'ref',
          'expires_in': 900,
          'user': {'id': 'u', 'full_name': 'n', 'email': 'e@e.com'}
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AuthSession.fromJson({
          'access_token': 'acc',
          'expires_in': 900,
          'user': {'id': 'u', 'full_name': 'n', 'email': 'e@e.com'}
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AuthSession.fromJson({
          'access_token': 'acc',
          'refresh_token': 'ref',
          'expires_in': 900,
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
