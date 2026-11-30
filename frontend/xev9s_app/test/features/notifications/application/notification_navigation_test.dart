import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/application/notification_navigation.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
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
        VehicleSummary(
          vehicleId: 'veh_2',
          name: 'XEV Two',
          model: 'XEV 9S',
          identifier: 'veh_2',
          associationStatus: AssociationStatus.associated,
        ),
      ];
}

class _FakeSelectedVehicle extends SelectedVehicleNotifier {
  @override
  String? build() => 'veh_1';

  @override
  Future<void> select(String id) async {
    state = id;
  }
}

void main() {
  late _MockNotificationRepository repo;

  setUp(() {
    repo = _MockNotificationRepository();
  });

  AppNotification makeNotif({
    required String id,
    required String vehicleId,
    NotificationLink? link,
  }) {
    return AppNotification(
      notificationId: id,
      vehicleId: vehicleId,
      type: NotificationType.tripCompleted,
      category: NotificationCategory.vehicle,
      title: 'Trip done',
      message: 'Arrived',
      occurredAt: DateTime.utc(2026, 11, 30),
      read: false,
      link: link,
    );
  }

  testWidgets('openNotification switches known different vehicle with snackbar and navigates', (tester) async {
    when(() => repo.setRead('n1', true))
        .thenAnswer((_) async => makeNotif(id: 'n1', vehicleId: 'veh_2').copyWith(read: true));

    String? navigatedTo;
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          notificationRepositoryProvider.overrideWithValue(repo),
          vehiclesControllerProvider.overrideWith(_FakeVehiclesController.new),
          selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                ref.watch(vehiclesControllerProvider);
                return ElevatedButton(
                  onPressed: () => openNotification(
                    ref,
                    context,
                    makeNotif(
                      id: 'n1',
                      vehicleId: 'veh_2',
                      link: const NotificationLink(
                        screen: AppScreen.trips,
                        referenceId: 'trp_1',
                      ),
                    ),
                    navigate: (r) => navigatedTo = r,
                  ),
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(capturedRef.read(selectedVehicleProvider), 'veh_2');
    expect(navigatedTo, '/trips/trp_1');
    expect(find.text('Switched to XEV Two'), findsOneWidget);
    verify(() => repo.setRead('n1', true)).called(1);
  });

  testWidgets('openNotification skips switching for unknown vehicle and opens detail only', (tester) async {
    when(() => repo.setRead('n2', true))
        .thenAnswer((_) async => makeNotif(id: 'n2', vehicleId: 'veh_unknown').copyWith(read: true));

    String? navigatedTo;
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          notificationRepositoryProvider.overrideWithValue(repo),
          vehiclesControllerProvider.overrideWith(_FakeVehiclesController.new),
          selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                ref.watch(vehiclesControllerProvider);
                return ElevatedButton(
                  onPressed: () => openNotification(
                    ref,
                    context,
                    makeNotif(
                      id: 'n2',
                      vehicleId: 'veh_unknown',
                      link: const NotificationLink(screen: AppScreen.home),
                    ),
                    navigate: (r) => navigatedTo = r,
                  ),
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(capturedRef.read(selectedVehicleProvider), 'veh_1');
    expect(navigatedTo, '/notifications/n2');
    expect(find.textContaining('Switched to'), findsNothing);
  });
}
