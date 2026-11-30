import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/notifications/presentation/notification_detail_page.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(
          userId: 'u1',
          name: 'User',
          email: 'u@test.com',
        ),
      );
}

class _FakeVehiclesController extends VehiclesController {
  @override
  FutureOr<List<VehicleSummary>> build() async => const [
        VehicleSummary(
          vehicleId: 'veh_1',
          name: 'XEV One',
          model: 'XEV 9S',
          identifier: 'veh_1',
          associationStatus: AssociationStatus.associated,
        ),
      ];
}

class _FakeSelectedVehicle extends SelectedVehicleNotifier {
  @override
  String? build() => 'veh_1';
}

void main() {
  late _MockNotificationRepository repo;

  setUp(() {
    repo = _MockNotificationRepository();
    when(() => repo.unreadCount()).thenAnswer((_) async => 1);
  });

  Widget buildApp(String id) {
    final router = GoRouter(
      initialLocation: '/notifications/$id',
      routes: [
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const Scaffold(body: Text('Notifications List')),
          routes: [
            GoRoute(
              path: ':notificationId',
              builder: (_, state) => NotificationDetailPage(
                notificationId: state.pathParameters['notificationId'] ?? '',
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/trips/:tripId',
          builder: (_, state) =>
              Scaffold(body: Text('Trip ${state.pathParameters['tripId']}')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        notificationRepositoryProvider.overrideWithValue(repo),
        vehiclesControllerProvider.overrideWith(_FakeVehiclesController.new),
        selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('marks unread as read on open, toggles unread, and navigates via Open button', (tester) async {
    final unread = AppNotification(
      notificationId: 'n1',
      vehicleId: 'veh_1',
      type: NotificationType.tripCompleted,
      category: NotificationCategory.vehicle,
      title: 'Trip complete',
      message: 'Arrived safely.',
      occurredAt: DateTime.utc(2026, 11, 30, 10),
      read: false,
      link: const NotificationLink(screen: AppScreen.trips, referenceId: 'trp_1'),
    );

    when(() => repo.get('n1')).thenAnswer((_) async => unread);
    when(() => repo.setRead('n1', true))
        .thenAnswer((_) async => unread.copyWith(read: true));
    when(() => repo.setRead('n1', false))
        .thenAnswer((_) async => unread.copyWith(read: false));

    await tester.pumpWidget(buildApp('n1'));
    await tester.pumpAndSettle();

    expect(find.text('Trip complete'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Open trip'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_read_detail_button')));
    await tester.pumpAndSettle();
    expect(find.text('Unread'), findsOneWidget);

    await tester.tap(find.byKey(const Key('open_destination_button')));
    await tester.pumpAndSettle();
    expect(find.text('Trip trp_1'), findsOneWidget);
  });

  testWidgets('shows Notification not found on 404', (tester) async {
    when(() => repo.get('missing')).thenThrow(
      const AppError(
        code: ApiErrorCode.notFound,
        message: 'Not found',
        httpStatus: 404,
      ),
    );

    await tester.pumpWidget(buildApp('missing'));
    await tester.pumpAndSettle();

    expect(find.text('Notification not found'), findsOneWidget);
    await tester.tap(find.text('Back to notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications List'), findsOneWidget);
  });
}
