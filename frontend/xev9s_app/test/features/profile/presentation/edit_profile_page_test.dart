import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/profile/data/profile_repository.dart';
import 'package:xev9s_app/features/profile/domain/user_profile.dart';
import 'package:xev9s_app/features/profile/presentation/edit_profile_page.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  @override
  void updateUserName(String name) {
    final cur = state;
    if (cur is AuthAuthenticated) {
      state = AuthAuthenticated(
        UserSummary(userId: cur.user.userId, name: name, email: cur.user.email),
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
  Future<void> logout() async {}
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
  int updateCalls = 0;
  Completer<UserProfile>? pendingUpdate;
  Object? updateError;

  @override
  Future<UserProfile> getProfile() async => profile;

  @override
  Future<UserProfile> updateName(String name) async {
    updateCalls++;
    if (pendingUpdate != null) return pendingUpdate!.future;
    if (updateError != null) throw updateError!;
    profile = profile.copyWith(name: name.trim());
    return profile;
  }
}

void main() {
  Widget buildApp(_FakeProfileRepository repo) {
    final router = GoRouter(
      initialLocation: '/profile/edit',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => Consumer(
            builder: (_, ref, _) {
              final auth = ref.watch(authControllerProvider);
              final name = auth is AuthAuthenticated ? auth.user.name : '';
              return Scaffold(body: Text('Profile: $name'));
            },
          ),
        ),
        GoRoute(
          path: '/profile/edit',
          builder: (_, _) => const EditProfilePage(),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        profileRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('EditProfilePage Widget Tests', () {
    testWidgets('Save disabled until valid+changed, double tap sends once, success updates name', (tester) async {
      final completer = Completer<UserProfile>();
      final repo = _FakeProfileRepository()..pendingUpdate = completer;

      await tester.pumpWidget(buildApp(repo));
      await tester.pumpAndSettle();

      FilledButton saveBtn() =>
          tester.widget<FilledButton>(find.byKey(const Key('edit_profile_save_btn')));

      // Unchanged -> disabled
      expect(saveBtn().onPressed, isNull);

      // Clear name -> validation error, disabled
      await tester.enterText(
        find.byKey(const Key('edit_profile_name_field')),
        '   ',
      );
      await tester.pumpAndSettle();
      expect(saveBtn().onPressed, isNull);

      // Valid & changed -> enabled
      await tester.enterText(
        find.byKey(const Key('edit_profile_name_field')),
        'Priya Sharma',
      );
      await tester.pumpAndSettle();
      expect(saveBtn().onPressed, isNotNull);

      // Double tap sends once
      await tester.tap(find.byKey(const Key('edit_profile_save_btn')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('edit_profile_save_btn')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(repo.updateCalls, 1);

      completer.complete(
        const UserProfile(
          userId: 'u1',
          name: 'Priya Sharma',
          email: 'a@b.com',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Profile updated'), findsOneWidget);
      expect(find.text('Profile: Priya Sharma'), findsOneWidget);
    });

    testWidgets('surfaces server field error under field and shows discard prompt on back', (tester) async {
      final repo = _FakeProfileRepository()
        ..updateError = const AppError(
          code: ApiErrorCode.validationError,
          message: 'Validation failed',
          details: [ApiErrorDetail(field: 'name', issue: 'Reserved name')],
        );

      await tester.pumpWidget(buildApp(repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('edit_profile_name_field')),
        'Admin',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit_profile_save_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Reserved name'), findsOneWidget);

      // Tap back with unsaved changes -> Discard prompt
      await tester.tap(find.byKey(const Key('edit_profile_back_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit_profile_name_field')), findsOneWidget);

      await tester.tap(find.byKey(const Key('edit_profile_back_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Profile: Aarav'), findsOneWidget);
    });
  });
}
