import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/profile/application/profile_provider.dart';
import 'package:xev9s_app/features/profile/data/profile_repository.dart';
import 'package:xev9s_app/features/profile/domain/user_profile.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  String? updatedName;

  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  @override
  void updateUserName(String name) {
    updatedName = name;
    final cur = state;
    if (cur is AuthAuthenticated) {
      state = AuthAuthenticated(
        UserSummary(
          userId: cur.user.userId,
          name: name,
          email: cur.user.email,
        ),
      );
    }
  }

  @override
  Future<void> checkSession() async {}
  @override
  Future<void> login(String identifier, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> register(String name, String email, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> logout() async => state = const AuthUnauthenticated();
  @override
  Future<void> handleSessionExpired() async {}
  @override
  void consumeSessionExpiredReason() {}
}

class _FakeProfileRepository implements ProfileRepository {
  UserProfile profile = const UserProfile(
    userId: 'u1',
    name: 'Aarav',
    email: 'a@b.com',
  );
  Object? updateError;

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<UserProfile> updateName(String name) async {
    if (updateError != null) throw updateError!;
    profile = profile.copyWith(name: name.trim());
    return profile;
  }
}

void main() {
  group('profileProvider', () {
    test('loads profile and updateName updates profile AND AuthController', () async {
      final repo = _FakeProfileRepository();
      final authFake = _FakeAuthController();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authFake),
          profileRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final loaded = await container.read(profileProvider.future);
      expect(loaded.name, 'Aarav');

      final ok = await container
          .read(profileProvider.notifier)
          .updateName('Priya Sharma');
      expect(ok, isTrue);
      expect(container.read(profileProvider).asData?.value.name, 'Priya Sharma');
      expect(authFake.updatedName, 'Priya Sharma');
      expect(
        (container.read(authControllerProvider) as AuthAuthenticated).user.name,
        'Priya Sharma',
      );
      expect(container.read(profileSaveStateProvider).error, isNull);
    });

    test('updateName surfaces fieldErrors and keeps previous state on failure', () async {
      final repo = _FakeProfileRepository()
        ..updateError = const AppError(
          code: ApiErrorCode.validationError,
          message: 'Validation failed',
          details: [ApiErrorDetail(field: 'name', issue: 'Name is invalid')],
        );
      final authFake = _FakeAuthController();
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authFake),
          profileRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(profileProvider.future);

      final ok =
          await container.read(profileProvider.notifier).updateName('Bad');
      expect(ok, isFalse);
      expect(container.read(profileProvider).asData?.value.name, 'Aarav');
      expect(authFake.updatedName, isNull);
      expect(
        container.read(profileSaveStateProvider).fieldErrors['name'],
        'Name is invalid',
      );
    });
  });
}
