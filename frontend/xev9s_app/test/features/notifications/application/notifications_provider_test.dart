import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/core/realtime/realtime_providers.dart';
import 'package:xev9s_app/core/realtime/realtime_service.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/application/notifications_provider.dart';
import 'package:xev9s_app/features/notifications/application/unread_count_provider.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/vehicles/domain/realtime_event.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

class _FakeRealtimeService implements RealtimeService {
  final eventsController = StreamController<RealtimeEvent>.broadcast();
  final connController = StreamController<RealtimeConnectionState>.broadcast();
  final resyncController = StreamController<void>.broadcast();

  @override
  Stream<RealtimeEvent> get events => eventsController.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => connController.stream;

  @override
  RealtimeConnectionState get currentConnectionState =>
      RealtimeConnectionState.connected;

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

class _TestSelectedVehicle extends SelectedVehicleNotifier {
  @override
  String? build() => 'veh_1';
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

  AppNotification makeItem(
    String id, {
    String vehicleId = 'veh_1',
    NotificationCategory category = NotificationCategory.charging,
    bool read = false,
    DateTime? occurredAt,
  }) {
    return AppNotification(
      notificationId: id,
      vehicleId: vehicleId,
      type: NotificationType.chargingStarted,
      category: category,
      title: 'Title $id',
      message: 'Message $id',
      occurredAt: occurredAt ?? DateTime.utc(2026, 11, 30, 10),
      read: read,
    );
  }

  setUp(() {
    repo = _MockNotificationRepository();
    realtime = _FakeRealtimeService();
    when(() => repo.unreadCount()).thenAnswer((_) async => 5);
  });

  tearDown(() {
    realtime.dispose();
  });

  test('loads first page, loads more without duplicates, and keeps items on loadMore failure', () async {
    final page1 = List.generate(
      20,
      (i) => makeItem('n_${i + 1}', occurredAt: DateTime.utc(2026, 11, 30, 10, 20 - i)),
    );
    final page2 = [
      makeItem('n_20'), // duplicate id across page boundary
      makeItem('n_21', occurredAt: DateTime.utc(2026, 11, 29)),
    ];

    when(() => repo.list(
          vehicleId: null,
          read: null,
          category: null,
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: page1,
        pagination: const Pagination(
          page: 1,
          pageSize: 20,
          totalItems: 22,
          totalPages: 2,
        ),
      ),
    );
    when(() => repo.list(
          vehicleId: null,
          read: null,
          category: null,
          page: 2,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: page2,
        pagination: const Pagination(
          page: 2,
          pageSize: 20,
          totalItems: 22,
          totalPages: 2,
        ),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _TestAuthController(authed)),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        selectedVehicleProvider.overrideWith(_TestSelectedVehicle.new),
      ],
    );
    addTearDown(container.dispose);

    final initial = await container.read(notificationsProvider.future);
    expect(initial.items.length, 20);
    expect(initial.hasMore, isTrue);

    await container.read(notificationsProvider.notifier).loadMore();
    final afterPage2 = container.read(notificationsProvider).requireValue;
    expect(afterPage2.items.length, 21); // n_20 de-duped
    expect(afterPage2.hasMore, isFalse);

    // Extra loadMore when hasMore=false does nothing
    await container.read(notificationsProvider.notifier).loadMore();
    verify(() => repo.list(
          vehicleId: null,
          read: null,
          category: null,
          page: 2,
          pageSize: 20,
        )).called(1);
  });

  test('filters reload list, live insert respects filters/order, and resync keeps later pages', () async {
    final t1 = DateTime.utc(2026, 11, 30, 10, 0);
    final t2 = DateTime.utc(2026, 11, 30, 9, 0);

    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [makeItem('n1', occurredAt: t1)],
        pagination: const Pagination(
          page: 1,
          pageSize: 20,
          totalItems: 2,
          totalPages: 2,
        ),
      ),
    );
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 2,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [makeItem('n2', occurredAt: t2)],
        pagination: const Pagination(
          page: 2,
          pageSize: 20,
          totalItems: 2,
          totalPages: 2,
        ),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _TestAuthController(authed)),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        selectedVehicleProvider.overrideWith(_TestSelectedVehicle.new),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(notificationsProvider, (_, _) {});
    addTearDown(sub.close);
    await container.read(notificationsProvider.future);
    await container.read(notificationsProvider.notifier).loadMore();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(container.read(notificationsProvider).requireValue.items.length, 2);

    // Live insert matching filters goes to top
    realtime.eventsController.add(
      RealtimeEvent(
        type: RealtimeEventType.notificationCreated,
        vehicleId: 'veh_1',
        timestamp: DateTime.utc(2026, 11, 30, 11),
        rawData: {
          'notificationId': 'live_top',
          'vehicleId': 'veh_1',
          'type': 'CHARGING_COMPLETED',
          'category': 'CHARGING',
          'title': 'Live top',
          'message': 'Done',
          'occurredAt': '2026-11-30T11:00:00.000Z',
          'read': false,
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      container.read(notificationsProvider).requireValue.items.first.notificationId,
      'live_top',
    );

    // Resync refreshes page 1 while preserving page 2 item n2
    realtime.resyncController.add(null);
    await Future<void>.delayed(Duration.zero);
    final resyncedIds = container
        .read(notificationsProvider)
        .requireValue
        .items
        .map((e) => e.notificationId)
        .toList();
    expect(resyncedIds, containsAll(['n1', 'n2']));

    // Apply unreadOnly + category filter -> reloads and ignores non-matching live
    await container.read(notificationsProvider.notifier).setFilters(
          const NotificationsFilters(
            unreadOnly: true,
            category: NotificationCategory.battery,
          ),
        );
    realtime.eventsController.add(
      RealtimeEvent(
        type: RealtimeEventType.notificationCreated,
        vehicleId: 'veh_1',
        timestamp: DateTime.utc(2026, 11, 30, 12),
        rawData: {
          'notificationId': 'wrong_cat',
          'vehicleId': 'veh_1',
          'type': 'CHARGING_STARTED',
          'category': 'CHARGING',
          'title': 'Ignored',
          'message': 'Wrong category',
          'occurredAt': '2026-11-30T12:00:00.000Z',
          'read': false,
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      container
          .read(notificationsProvider)
          .requireValue
          .items
          .any((e) => e.notificationId == 'wrong_cat'),
      isFalse,
    );
  });

  test('markRead/markUnread optimistic update with rollback and unreadOnly visibility', () async {
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [makeItem('n1', read: false)],
        pagination: const Pagination(
          page: 1,
          pageSize: 20,
          totalItems: 1,
          totalPages: 1,
        ),
      ),
    );
    when(() => repo.setRead('n1', true)).thenThrow(Exception('network'));

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _TestAuthController(authed)),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        selectedVehicleProvider.overrideWith(_TestSelectedVehicle.new),
      ],
    );
    addTearDown(container.dispose);

    container.read(unreadCountProvider);
    await container.read(notificationsProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 5);

    // Failed markRead rolls back item and unreadCount
    final ok = await container.read(notificationsProvider.notifier).markRead('n1');
    expect(ok, isFalse);
    expect(container.read(notificationsProvider).requireValue.items.first.read, isFalse);
    expect(container.read(unreadCountProvider), 5);

    // Successful markRead under unreadOnly keeps item visible until refresh
    await container.read(notificationsProvider.notifier).setFilters(
          const NotificationsFilters(unreadOnly: true),
        );
    when(() => repo.setRead('n1', true))
        .thenAnswer((_) async => makeItem('n1', read: true));
    final ok2 = await container.read(notificationsProvider.notifier).markRead('n1');
    expect(ok2, isTrue);
    final itemsAfter = container.read(notificationsProvider).requireValue.items;
    expect(itemsAfter.length, 1);
    expect(itemsAfter.first.read, isTrue);
    expect(container.read(unreadCountProvider), 4);
  });

  test('resets on logout', () async {
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(items: [makeItem('n1')]),
    );
    final authCtrl = _TestAuthController(authed);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => authCtrl),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        selectedVehicleProvider.overrideWith(_TestSelectedVehicle.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(notificationsProvider.future);
    expect(container.read(notificationsProvider).requireValue.items.length, 1);

    authCtrl.setAuth(const AuthUnauthenticated());
    final afterLogout = await container.read(notificationsProvider.future);
    expect(afterLogout.items, isEmpty);
  });
}
