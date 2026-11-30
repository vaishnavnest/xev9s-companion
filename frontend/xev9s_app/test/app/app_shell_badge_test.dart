import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xev9s_app/app/app_shell.dart';
import 'package:xev9s_app/core/realtime/realtime_providers.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/application/unread_count_provider.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';

class _StubUnreadCountNotifier extends UnreadCountNotifier {
  _StubUnreadCountNotifier(this._initial);
  final int _initial;

  @override
  int build() => _initial;
}

class _StubAuthController extends AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(
          userId: 'u1',
          name: 'User',
          email: 'u@test.com',
        ),
      );
}

class _StubVehiclesController extends VehiclesController {
  @override
  FutureOr<List<VehicleSummary>> build() async => const [];
}

Widget _buildShellApp({
  required int unreadCount,
  required Size size,
}) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          for (final path in [
            '/home',
            '/location',
            '/charging',
            '/controls',
            '/trips',
            '/analytics',
            '/notifications',
            '/profile',
          ])
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: path,
                  builder: (_, _) => Scaffold(body: Text('Page $path')),
                ),
              ],
            ),
        ],
      ),
    ],
  );

  return ProviderScope(
    key: ValueKey<int>(unreadCount),
    overrides: [
      unreadCountProvider.overrideWith(() => _StubUnreadCountNotifier(unreadCount)),
      authControllerProvider.overrideWith(_StubAuthController.new),
      vehiclesControllerProvider.overrideWith(_StubVehiclesController.new),
      realtimeCoordinatorProvider.overrideWith((_) {}),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp.router(
        routerConfig: router,
      ),
    ),
  );
}

void main() {
  testWidgets('hides badge at 0 and shows 5 and 99+ on wide NavigationRail with Semantics', (tester) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildShellApp(unreadCount: 0, size: const Size(1024, 800)));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsNothing);

    await tester.pumpWidget(_buildShellApp(unreadCount: 5, size: const Size(1024, 800)));
    await tester.pumpAndSettle();
    expect(find.text('5'), findsWidgets);
    expect(find.bySemanticsLabel('Notifications, 5 unread'), findsWidgets);

    await tester.pumpWidget(_buildShellApp(unreadCount: 150, size: const Size(1024, 800)));
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsWidgets);
  });

  testWidgets('shows badge on narrow NavigationBar More icon', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildShellApp(unreadCount: 5, size: const Size(400, 800)));
    await tester.pumpAndSettle();
    expect(find.text('5'), findsWidgets);
    expect(find.bySemanticsLabel('Notifications, 5 unread'), findsWidgets);
  });
}
