import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/profile/data/preferences_repository.dart';
import 'package:xev9s_app/features/profile/data/profile_repository.dart';
import 'package:xev9s_app/features/profile/domain/preferences.dart';
import 'package:xev9s_app/features/profile/domain/user_profile.dart';
import 'package:xev9s_app/features/profile/presentation/profile_page.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_connectivity.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';
import 'package:xev9s_app/shared/widgets/error_view.dart';
import 'package:xev9s_app/shared/widgets/loading_view.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  _FakeAuthController(this.initialState);
  final AuthState initialState;
  bool logoutCalled = false;

  @override
  AuthState build() => initialState;

  @override
  Future<void> checkSession() async {}
  @override
  Future<void> login(String identifier, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> register(String name, String email, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> logout() async {
    logoutCalled = true;
    state = const AuthUnauthenticated();
  }

  @override
  Future<void> handleSessionExpired() async {}
  @override
  void consumeSessionExpiredReason() {}
  @override
  void updateUserName(String name) {}
}

class _FakeProfileRepository implements ProfileRepository {
  Completer<UserProfile>? pending;
  Object? error;
  UserProfile profile = UserProfile(
    userId: 'usr_001',
    name: 'Aarav Sharma',
    email: 'aarav@example.com',
    createdAt: DateTime(2026, 1, 15),
  );

  @override
  Future<UserProfile> getProfile() async {
    if (pending != null) return pending!.future;
    if (error != null) throw error!;
    return profile;
  }

  @override
  Future<UserProfile> updateName(String name) async =>
      profile.copyWith(name: name);
}

class _FakePreferencesRepository implements PreferencesRepository {
  @override
  Future<Preferences> getPreferences() async => Preferences.defaults();
  @override
  Future<Preferences> savePreferences(Preferences preferences) async =>
      preferences;
}

class _FakeVehiclesController extends VehiclesController {
  _FakeVehiclesController(this._vehicles);
  final List<VehicleSummary> _vehicles;

  @override
  FutureOr<List<VehicleSummary>> build() async => _vehicles;
}

void main() {
  const testUser = UserSummary(
    userId: 'usr_001',
    name: 'Aarav Sharma',
    email: 'aarav@example.com',
  );

  final vehicles = [
    const VehicleSummary(
      vehicleId: 'v1',
      name: 'My XEV 9S',
      model: 'XEV 9S Pack Three',
      identifier: 'VIN-001',
      associationStatus: AssociationStatus.associated,
      connectivity: VehicleConnectivity.online,
    ),
    const VehicleSummary(
      vehicleId: 'v2',
      name: 'City EV',
      model: 'XEV 9S Pack Two',
      identifier: 'VIN-002',
      associationStatus: AssociationStatus.associated,
      connectivity: VehicleConnectivity.offline,
    ),
  ];

  Widget buildApp({
    required _FakeAuthController auth,
    required _FakeProfileRepository profileRepo,
    List<VehicleSummary> vehicleList = const [],
  }) {
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(path: '/profile', builder: (_, _) => const ProfilePage()),
        GoRoute(
          path: '/profile/edit',
          builder: (_, _) => const Scaffold(body: Text('Edit Screen')),
        ),
        GoRoute(
          path: '/profile/preferences',
          builder: (_, _) => const Scaffold(body: Text('Prefs Screen')),
        ),
        GoRoute(
          path: '/vehicles',
          builder: (_, _) => const Scaffold(body: Text('Vehicles Screen')),
        ),
        GoRoute(
          path: '/vehicles/add',
          builder: (_, _) => const Scaffold(body: Text('Add Vehicle')),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login Screen')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        profileRepositoryProvider.overrideWithValue(profileRepo),
        preferencesRepositoryProvider
            .overrideWithValue(_FakePreferencesRepository()),
        vehiclesControllerProvider
            .overrideWith(() => _FakeVehiclesController(vehicleList)),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('ProfilePage Widget Tests', () {
    testWidgets('shows loading then error with retry, then data', (tester) async {
      final completer = Completer<UserProfile>();
      final repo = _FakeProfileRepository()..pending = completer;

      await tester.pumpWidget(
        buildApp(
          auth: _FakeAuthController(const AuthAuthenticated(testUser)),
          profileRepo: repo,
        ),
      );
      await tester.pump();
      expect(find.byType(LoadingView), findsOneWidget);

      completer.completeError(
        const AppError(
          code: ApiErrorCode.internalError,
          message: 'Server down',
          retryable: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsOneWidget);

      repo.pending = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('AS'), findsOneWidget);
      expect(find.text('aarav@example.com'), findsOneWidget);
      expect(find.byKey(const Key('profile_member_since_text')), findsOneWidget);
    });

    testWidgets('hides member since when createdAt is null and selects vehicle on tap', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = _FakeProfileRepository()
        ..profile = const UserProfile(
          userId: 'usr_001',
          name: 'Priya',
          email: 'priya@example.com',
          createdAt: null,
        );

      await tester.pumpWidget(
        buildApp(
          auth: _FakeAuthController(const AuthAuthenticated(testUser)),
          profileRepo: repo,
          vehicleList: vehicles,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profile_member_since_text')), findsNothing);
      expect(find.text('My XEV 9S'), findsOneWidget);
      expect(find.text('City EV'), findsOneWidget);

      await tester.tap(find.byKey(const Key('profile_vehicle_row_v2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('profile_vehicle_selected_v2')),
        findsOneWidget,
      );
    });

    testWidgets('logout confirm dialog: cancel does nothing, confirm logs out', (tester) async {
      final auth = _FakeAuthController(const AuthAuthenticated(testUser));
      await tester.pumpWidget(
        buildApp(
          auth: auth,
          profileRepo: _FakeProfileRepository(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('profile_logout_btn')));
      await tester.tap(find.byKey(const Key('profile_logout_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Log out?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(auth.logoutCalled, isFalse);

      await tester.tap(find.byKey(const Key('profile_logout_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();

      expect(auth.logoutCalled, isTrue);
      expect(find.text('Login Screen'), findsOneWidget);
    });
  });
}
