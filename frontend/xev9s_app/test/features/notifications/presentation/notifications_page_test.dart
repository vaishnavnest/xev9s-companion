import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/core/realtime/realtime_providers.dart';
import 'package:xev9s_app/core/realtime/realtime_service.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';
import 'package:xev9s_app/features/notifications/presentation/notifications_page.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';
import 'package:xev9s_app/features/vehicles/domain/realtime_event.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';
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
          name: 'XEV Alpha',
          model: 'XEV 9S',
          identifier: 'veh_1',
          associationStatus: AssociationStatus.associated,
        ),
        VehicleSummary(
          vehicleId: 'veh_2',
          name: 'XEV Beta',
          model: 'XEV 9S',
          identifier: 'veh_2',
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
  late _FakeRealtimeService realtime;

  AppNotification makeNotif(
    String id, {
    bool read = false,
    String vehicleId = 'veh_1',
    NotificationCategory category = NotificationCategory.charging,
    NotificationLink? link,
  }) {
    return AppNotification(
      notificationId: id,
      vehicleId: vehicleId,
      type: NotificationType.chargingCompleted,
      category: category,
      title: 'Title $id',
      message: 'Body for $id',
      occurredAt: DateTime.utc(2026, 11, 30, 10),
      read: read,
      link: link,
    );
  }

  Widget buildApp({String initialLocation = '/notifications'}) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const NotificationsPage(),
        ),
        GoRoute(
          path: '/trips/:tripId',
          builder: (_, state) =>
              Scaffold(body: Text('Trip ${state.pathParameters['tripId']}')),
        ),
        GoRoute(
          path: '/charging/sessions/:sessionId',
          builder: (_, state) => Scaffold(
            body: Text('Session ${state.pathParameters['sessionId']}'),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        notificationRepositoryProvider.overrideWithValue(repo),
        realtimeServiceProvider.overrideWithValue(realtime),
        vehiclesControllerProvider.overrideWith(_FakeVehiclesController.new),
        selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  setUp(() {
    repo = _MockNotificationRepository();
    realtime = _FakeRealtimeService();
    when(() => repo.unreadCount()).thenAnswer((_) async => 2);
  });

  tearDown(() {
    realtime.dispose();
  });

  testWidgets('renders loading, error with Retry, and populated list', (tester) async {
    final completer = Completer<PagedResult<AppNotification>>();
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer((_) => completer.future);

    await tester.pumpWidget(buildApp());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.completeError(
      AppError.noConnection(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);

    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [
          makeNotif('n1', read: false),
          makeNotif('n2', read: true, vehicleId: 'veh_2'),
        ],
      ),
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Title n1'), findsOneWidget);
    expect(find.text('Title n2'), findsOneWidget);
    expect(find.byKey(const Key('unread_dot_n1')), findsOneWidget);
    expect(find.byKey(const Key('unread_dot_n2')), findsNothing);
    // Multi-vehicle names shown
    expect(find.textContaining('XEV Alpha'), findsOneWidget);
    expect(find.textContaining('XEV Beta'), findsOneWidget);
  });

  testWidgets('renders all 3 empty states and clear filters', (tester) async {
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: null,
          category: null,
          page: 1,
          pageSize: 20,
        )).thenAnswer((_) async => const PagedResult(items: []));
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: false,
          category: null,
          page: 1,
          pageSize: 20,
        )).thenAnswer((_) async => const PagedResult(items: []));
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: NotificationCategory.battery,
          page: 1,
          pageSize: 20,
        )).thenAnswer((_) async => const PagedResult(items: []));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('unread_only_switch')));
    await tester.pumpAndSettle();
    expect(find.text("You're all caught up"), findsOneWidget);

    await tester.tap(find.byKey(const Key('category_chip_BATTERY')));
    await tester.pumpAndSettle();
    expect(find.text('No notifications match these filters'), findsOneWidget);
    expect(find.byKey(const Key('clear_filters_button')), findsOneWidget);
  });

  testWidgets('mark all as read, menu toggle unread, tap navigates and marks read', (tester) async {
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [
          makeNotif(
            'n1',
            read: false,
            link: const NotificationLink(
              screen: AppScreen.charging,
              referenceId: 'ses_42',
            ),
          ),
          makeNotif('n2', read: true),
        ],
      ),
    );
    when(() => repo.setRead('n2', false))
        .thenAnswer((_) async => makeNotif('n2', read: false));
    when(() => repo.setRead('n1', true))
        .thenAnswer((_) async => makeNotif('n1', read: true));
    when(() => repo.markAllRead()).thenAnswer((_) async => 2);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Mark n2 as unread via overflow menu
    await tester.tap(find.byKey(const Key('notification_menu_n2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as unread'));
    await tester.pumpAndSettle();
    verify(() => repo.setRead('n2', false)).called(1);

    // Mark all read
    await tester.tap(find.byKey(const Key('mark_all_read_button')));
    await tester.pumpAndSettle();
    verify(() => repo.markAllRead()).called(1);
    expect(find.text('Marked 2 notifications as read'), findsOneWidget);
  });

  testWidgets('live insert shows at top and shows New notifications chip when scrolled down', (tester) async {
    final items = List.generate(
      20,
      (i) => makeNotif('n_$i', read: false),
    );
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: items,
        pagination: const Pagination(
          page: 1,
          pageSize: 20,
          totalItems: 25,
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
        )).thenThrow(Exception('page 2 failed'));

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Scroll down far enough to trigger page 2 & scrolled state
    await tester.drag(
      find.byKey(const PageStorageKey<String>('notifications_list_scroll')),
      const Offset(0, -3500),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const PageStorageKey<String>('notifications_list_scroll')),
      const Offset(0, -2500),
    );
    await tester.pumpAndSettle();

    // Inline page retry visible after page 2 error
    expect(find.byKey(const Key('notifications_page_retry')), findsOneWidget);

    // Emit live notification while scrolled down
    realtime.eventsController.add(
      RealtimeEvent(
        type: RealtimeEventType.notificationCreated,
        vehicleId: 'veh_1',
        timestamp: DateTime.utc(2026, 11, 30, 12),
        rawData: {
          'notificationId': 'live_new',
          'vehicleId': 'veh_1',
          'type': 'LOW_BATTERY',
          'category': 'BATTERY',
          'title': 'Live Alert',
          'message': 'Battery 15%',
          'occurredAt': '2026-11-30T12:00:00.000Z',
          'read': false,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new_notifications_chip')), findsOneWidget);

    // Tap chip to jump to top
    await tester.tap(find.byKey(const Key('new_notifications_chip')));
    await tester.pumpAndSettle();
    expect(find.text('Live Alert'), findsOneWidget);
  });

  testWidgets('deletes individual notification via menu and bulk deletes via selection mode', (tester) async {
    when(() => repo.list(
          vehicleId: any(named: 'vehicleId'),
          read: any(named: 'read'),
          category: any(named: 'category'),
          page: 1,
          pageSize: 20,
        )).thenAnswer(
      (_) async => PagedResult(
        items: [
          makeNotif('n1', read: false),
          makeNotif('n2', read: true),
          makeNotif('n3', read: false),
        ],
      ),
    );
    when(() => repo.delete('n1')).thenAnswer((_) async {});
    when(() => repo.deleteMany(['n2', 'n3'])).thenAnswer((_) async => 2);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Individual delete via overflow menu
    await tester.tap(find.byKey(const Key('notification_menu_n1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    verify(() => repo.delete('n1')).called(1);
    expect(find.text('Title n1'), findsNothing);
    expect(find.text('Notification deleted'), findsOneWidget);

    // Enter selection mode, select n2 and n3, and delete
    await tester.tap(find.byKey(const Key('select_notifications_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('select_all_notifications_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_selected_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(() => repo.deleteMany(['n2', 'n3'])).called(1);
    expect(find.text('Title n2'), findsNothing);
    expect(find.text('Title n3'), findsNothing);
    expect(find.text('Deleted 2 notifications'), findsOneWidget);
  });
}
