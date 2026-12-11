import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/application/auth_controller.dart';
import '../features/auth/presentation/help_support_page.dart';
import '../features/auth/presentation/legal_document_page.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/auth/presentation/register_page.dart';
import '../features/auth/presentation/splash_page.dart';
import '../features/vehicles/presentation/add_vehicle_page.dart';
import '../features/vehicles/presentation/vehicles_page.dart';
import '../features/vehicles/selected_vehicle_provider.dart';
import 'app_shell.dart';
import 'app_shell_routes.dart';
import 'router_redirect.dart';

/// Notifier signaling GoRouter to re-evaluate route redirection.
class RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

/// Provider managing GoRouter refresh events from auth and vehicle selection changes.
final routerRefreshProvider = Provider<RouterRefreshNotifier>((ref) {
  final notifier = RouterRefreshNotifier();
  ref.listen(authControllerProvider, (_, _) => notifier.trigger());
  ref.listen(selectedVehicleProvider, (_, _) => notifier.trigger());
  return notifier;
});

/// Creates a GoRouter instance wired to the application auth lifecycle.
GoRouter createAppRouter({
  required AuthState Function() getAuthState,
  required String? Function() getSelectedVehicleId,
  Listenable? refreshListenable,
  String initialLocation = '/splash',
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final rootKey = navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (_, state) => resolveAppRedirect(
      authState: getAuthState(),
      selectedVehicleId: getSelectedVehicleId(),
      matchedLocation: state.matchedLocation,
      uri: state.uri,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterPage()),
      GoRoute(path: '/terms', builder: (_, _) => const TermsOfServicePage()),
      GoRoute(path: '/privacy', builder: (_, _) => const PrivacyPolicyPage()),
      GoRoute(path: '/help', builder: (_, _) => const HelpSupportPage()),
      GoRoute(
        path: '/vehicles',
        builder: (_, _) => const VehiclesPage(),
        routes: [
          GoRoute(path: 'add', builder: (_, _) => const AddVehiclePage()),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: buildAppShellBranchRoutes(),
      ),
    ],
  );
}

/// Riverpod provider for GoRouter. Overridable in tests.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ref.watch(routerRefreshProvider);

  return createAppRouter(
    getAuthState: () => ref.read(authControllerProvider),
    getSelectedVehicleId: () => ref.read(selectedVehicleProvider),
    refreshListenable: refreshNotifier,
    initialLocation: '/splash',
  );
});
