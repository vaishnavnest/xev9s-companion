import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/notifications/application/notification_detail_provider.dart';
import 'package:xev9s_app/features/notifications/application/unread_count_provider.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(
          userId: 'u1',
          name: 'Test User',
          email: 'test@example.com',
        ),
      );
}

void main() {
  late _MockNotificationRepository repo;

  setUp(() {
    repo = _MockNotificationRepository();
  });

  AppNotification makeNotification({bool read = false}) {
    return AppNotification(
      notificationId: 'notif_1',
      vehicleId: 'veh_1',
      type: NotificationType.lowBattery,
      category: NotificationCategory.battery,
      title: 'Low battery',
      message: 'Battery at 15%',
      occurredAt: DateTime.utc(2026, 11, 24),
      read: read,
    );
  }

  test('loads notification by id and auto-marks unread as read', () async {
    when(() => repo.unreadCount()).thenAnswer((_) async => 3);
    when(() => repo.get('notif_1'))
        .thenAnswer((_) async => makeNotification(read: false));
    when(() => repo.setRead('notif_1', true))
        .thenAnswer((_) async => makeNotification(read: true));

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        notificationRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    // Initialize unreadCountProvider to 3.
    container.read(unreadCountProvider);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(unreadCountProvider), 3);

    final state = await container.read(notificationDetailProvider('notif_1').future);
    expect(state.isNotFound, isFalse);
    expect(state.notification?.read, isTrue);
    expect(container.read(unreadCountProvider), 2);
    verify(() => repo.setRead('notif_1', true)).called(1);
  });

  test('returns notFound state on 404 AppError', () async {
    when(() => repo.get('missing_id')).thenThrow(
      const AppError(
        code: ApiErrorCode.notFound,
        message: 'Not found',
        httpStatus: 404,
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        notificationRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final state =
        await container.read(notificationDetailProvider('missing_id').future);
    expect(state.isNotFound, isTrue);
    expect(state.notification, isNull);
  });
}
