import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/config/app_config.dart';
import 'package:xev9s_app/core/constants/app_constants.dart';
import 'package:xev9s_app/core/realtime/realtime_providers.dart';
import 'package:xev9s_app/core/realtime/realtime_service.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/application/unread_count_provider.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/domain/realtime_event.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

class _FakeRealtimeService implements RealtimeService {
  final eventsController = StreamController<RealtimeEvent>.broadcast();
  final connController = StreamController<RealtimeConnectionState>.broadcast();
  final resyncController = StreamController<void>.broadcast();
  RealtimeConnectionState _state = RealtimeConnectionState.disconnected;

  void emitConn(RealtimeConnectionState s) {
    _state = s;
    connController.add(s);
  }

  @override
  Stream<RealtimeEvent> get events => eventsController.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => connController.stream;

  @override
  RealtimeConnectionState get currentConnectionState => _state;

  @override
  Stream<void> get onResync => resyncController.stream;

  @override
  Future<void> connect({String? vehicleId}) async {}

  @override
  Future<void> disconnect() async {}

  @override
  void dispose() {
    eventsController.close();
    connController.close();
    resyncController.close();
  }
}

class _TestAuthController extends AuthController {
  _TestAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setAuth(AuthState next) => state = next;
}

class _TestVehiclesController extends VehiclesController {
  @override
  FutureOr<List<VehicleSummary>> build() async => const [];
}

void main() {
  late _MockNotificationRepository repo;
  late _FakeRealtimeService realtime;
  final authed = const AuthAuthenticated(
    UserSummary(
      userId: 'u1',
      name: 'User',
      email: 'u@test.com',
    ),
  );

  setUp(() {
    repo = _MockNotificationRepository();
    realtime = _FakeRealtimeService();
  });

  tearDown(() {
    realtime.dispose();
  });

  RealtimeEvent notifEvent(String id, {bool read = false}) {
    return RealtimeEvent(
      type: RealtimeEventType.notificationCreated,
      vehicleId: 'veh_1',
      timestamp: DateTime.utc(2026, 11, 30),
      rawData: {
        'notificationId': id,
        'vehicleId': 'veh_1',
        'type': 'LOW_BATTERY',
        'category': 'BATTERY',
        'title': 'Low battery',
        'message': '15%',
        'occurredAt': '2026-11-30T10:00:00.000Z',
        'read': read,
      },
    );
  }

  test('loads initial count, handles live +1 with de-dup, optimistic delta, and logout reset', () async {
    when(() => repo.unreadCount()).thenAnswer((_) async => 4);

    final authCtrl = _TestAuthController(authed);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => authCtrl),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        vehiclesControllerProvider.overrideWith(_TestVehiclesController.new),
      ],
    );
    addTearDown(container.dispose);

    // Keep unreadCountProvider subscribed.
    final sub = container.listen(unreadCountProvider, (_, _) {});
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 4);

    // New unread live notification -> +1
    realtime.eventsController.add(notifEvent('live_1', read: false));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 5);

    // Duplicate id -> ignored
    realtime.eventsController.add(notifEvent('live_1', read: false));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 5);

    // Already read live notification -> ignored
    realtime.eventsController.add(notifEvent('live_2', read: true));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 5);

    // Optimistic deltas & clamp >= 0
    container.read(unreadCountProvider.notifier).applyOptimisticDelta(-1);
    expect(container.read(unreadCountProvider), 4);
    container.read(unreadCountProvider.notifier).applyOptimisticDelta(-10);
    expect(container.read(unreadCountProvider), 0);

    // Logout resets to 0
    authCtrl.setAuth(const AuthUnauthenticated());
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 0);
  });

  test('server value wins on resync, reconnect, and app resume', () async {
    var serverValue = 2;
    when(() => repo.unreadCount()).thenAnswer((_) async => serverValue);

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _TestAuthController(authed)),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        vehiclesControllerProvider.overrideWith(_TestVehiclesController.new),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(unreadCountProvider, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 2);

    // Resync updates from server
    serverValue = 7;
    realtime.resyncController.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 7);

    // Reconnect updates from server
    serverValue = 5;
    realtime.emitConn(RealtimeConnectionState.connected);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 5);

    // Foreground resume updates from server
    serverValue = 9;
    await container.read(unreadCountProvider.notifier).onAppResumed();
    expect(container.read(unreadCountProvider), 9);
  });

  testWidgets('refresh timer runs only in polling or disconnected WS mode (fake time)', (tester) async {
    when(() => repo.unreadCount()).thenAnswer((_) async => 3);

    late WidgetRef capturedRef;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => _TestAuthController(authed)),
          notificationRepositoryProvider.overrideWithValue(repo),
          realtimeServiceProvider.overrideWithValue(realtime),
          vehiclesControllerProvider.overrideWith(_TestVehiclesController.new),
          realtimeModeProvider.overrideWithValue(RealtimeMode.ws),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (_, ref, _) {
              capturedRef = ref;
              ref.watch(unreadCountProvider);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(capturedRef.read(unreadCountProvider), 3);

    // Initially disconnected -> 1 initial call, then periodic every 60s
    verify(() => repo.unreadCount()).called(1);

    await tester.pump(
      const Duration(seconds: AppConstants.unreadCountRefreshSeconds),
    );
    await tester.pump();
    verify(() => repo.unreadCount()).called(1);

    // Connect WS -> triggers reconnect reconcile once, then timer stops
    realtime.emitConn(RealtimeConnectionState.connected);
    await tester.pump();
    verify(() => repo.unreadCount()).called(1);

    await tester.pump(
      const Duration(seconds: AppConstants.unreadCountRefreshSeconds * 2),
    );
    await tester.pump();
    verifyNever(() => repo.unreadCount());
  });
}
