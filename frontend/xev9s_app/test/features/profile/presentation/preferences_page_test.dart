import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/core/providers.dart';
import 'package:xev9s_app/core/theme/theme_provider.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/profile/application/preferences_provider.dart';
import 'package:xev9s_app/features/profile/data/preferences_repository.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/profile/presentation/preferences_page.dart';
import 'package:xev9s_app/shared/widgets/error_view.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  @override
  void updateUserName(String name) {}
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

class _FakePreferencesRepository implements PreferencesRepository {
  Preferences prefs = Preferences.defaults();
  Object? getError;
  Object? saveError;

  @override
  Future<Preferences> getPreferences() async {
    if (getError != null) throw getError!;
    return prefs;
  }

  @override
  Future<Preferences> savePreferences(Preferences preferences) async {
    if (saveError != null) throw saveError!;
    prefs = preferences;
    return preferences;
  }
}

void main() {
  Future<Widget> buildApp(_FakePreferencesRepository repo) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();

    final router = GoRouter(
      initialLocation: '/profile/preferences',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => const Scaffold(body: Text('Profile Home')),
        ),
        GoRoute(
          path: '/profile/preferences',
          builder: (_, _) => const PreferencesPage(),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        authControllerProvider.overrideWith(_FakeAuthController.new),
        preferencesRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('PreferencesPage Widget Tests', () {
    testWidgets('failed load shows ErrorView and keeps Save disabled', (tester) async {
      final repo = _FakePreferencesRepository()
        ..getError = const AppError(
          code: ApiErrorCode.internalError,
          message: 'Load failed',
        );

      await tester.pumpWidget(await buildApp(repo));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorView), findsOneWidget);
      final saveBtn =
          tester.widget<FilledButton>(find.byKey(const Key('prefs_save_btn')));
      expect(saveBtn.onPressed, isNull);
    });

    testWidgets('toggles, threshold disabled when LOW_BATTERY off, preview & save', (tester) async {
      final repo = _FakePreferencesRepository();
      await tester.pumpWidget(await buildApp(repo));
      await tester.pumpAndSettle();

      // Turn all off -> threshold slider disabled and note visible
      await tester.ensureVisible(find.byKey(const Key('prefs_turn_all_off_btn')));
      await tester.tap(find.byKey(const Key('prefs_turn_all_off_btn')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('prefs_low_battery_disabled_note')),
      );
      expect(
        find.byKey(const Key('prefs_low_battery_disabled_note')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('0 of 3 on'));
      expect(find.text('0 of 3 on'), findsOneWidget);

      final slider = tester.widget<Slider>(
        find.byKey(const Key('prefs_low_battery_slider')),
      );
      expect(slider.onChanged, isNull);

      // Turn all on
      await tester.ensureVisible(find.byKey(const Key('prefs_turn_all_on_btn')));
      await tester.tap(find.byKey(const Key('prefs_turn_all_on_btn')));
      await tester.pumpAndSettle();
      expect(find.text('3 of 3 on'), findsOneWidget);

      // Switch distance to Miles -> preview updates, but unitPreferencesProvider is still km
      await tester.ensureVisible(
        find.byKey(const Key('prefs_distance_unit_selector')),
      );
      await tester.tap(find.text('Miles'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Example: 100 km = 62.1 mi'), findsOneWidget);

      final ctx = tester.element(find.byType(PreferencesPage));
      final container = ProviderScope.containerOf(ctx);
      expect(container.read(unitPreferencesProvider).distance, DistanceUnit.km);

      // Save -> applies units
      await tester.tap(find.byKey(const Key('prefs_save_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Preferences saved'), findsOneWidget);
      expect(
        container.read(unitPreferencesProvider).distance,
        DistanceUnit.miles,
      );
    });

    testWidgets('unsaved changes guard prompts on back', (tester) async {
      final repo = _FakePreferencesRepository();
      await tester.pumpWidget(await buildApp(repo));
      await tester.pumpAndSettle();

      final lowBatterySwitch = find.byKey(
        Key('prefs_switch_${NotificationType.lowBattery.wireValue}'),
      );
      await tester.ensureVisible(lowBatterySwitch);
      await tester.tap(lowBatterySwitch);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('prefs_back_btn')));
      await tester.tap(find.byKey(const Key('prefs_back_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Discard'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profile Home'), findsOneWidget);
    });

    testWidgets('appearance theme defaults to system and persists changes locally', (tester) async {
      final repo = _FakePreferencesRepository();
      await tester.pumpWidget(await buildApp(repo));
      await tester.pumpAndSettle();

      final ctx = tester.element(find.byType(PreferencesPage));
      final container = ProviderScope.containerOf(ctx);
      expect(container.read(themeModeProvider), ThemeMode.system);

      final selector = find.byKey(const Key('prefs_theme_mode_selector'));
      await tester.ensureVisible(selector);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      final sp = container.read(sharedPreferencesProvider)!;
      expect(sp.getString('xev9s_theme_mode'), 'dark');

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(sp.getString('xev9s_theme_mode'), 'system');
    });
  });
}
