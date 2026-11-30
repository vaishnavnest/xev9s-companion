import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/features/notifications/data/notification_repository.dart';
import 'package:xev9s_app/features/notifications/domain/app_notification.dart';
import 'package:xev9s_app/features/notifications/domain/notification_enums.dart';

class _MockApiClient extends Mock implements ApiClient {}

void main() {
  late _MockApiClient apiClient;
  late ApiNotificationRepository repo;

  setUp(() {
    apiClient = _MockApiClient();
    repo = ApiNotificationRepository(apiClient: apiClient);
  });

  final sampleJson = <String, dynamic>{
    'notificationId': 'notif_1',
    'vehicleId': 'veh_1',
    'type': 'LOW_BATTERY',
    'category': 'BATTERY',
    'title': 'Low battery',
    'message': '18% left',
    'occurredAt': '2026-11-30T10:00:00.000Z',
    'read': false,
    'link': {'screen': 'CHARGING', 'referenceId': null},
  };

  test('list parses paginated response with filters', () async {
    when(() => apiClient.get<PagedResult<AppNotification>>(
          '/notifications',
          query: any(named: 'query'),
          parse: any(named: 'parse'),
        )).thenAnswer((invocation) async {
      final parse = invocation.namedArguments[#parse]
          as PagedResult<AppNotification> Function(Object?);
      return parse({
        'notifications': [sampleJson],
        'pagination': {
          'page': 1,
          'pageSize': 20,
          'totalItems': 1,
          'totalPages': 1,
        },
      });
    });

    final result = await repo.list(
      vehicleId: 'veh_1',
      read: false,
      category: NotificationCategory.battery,
      from: '2026-11-01',
      to: '2026-11-30',
      page: 1,
      pageSize: 20,
    );

    expect(result.items.length, 1);
    expect(result.items.first.notificationId, 'notif_1');
    expect(result.pagination?.totalItems, 1);
  });

  test('unreadCount, markAllRead, get, and setRead delegate to ApiClient', () async {
    when(() => apiClient.get<int>(
          '/notifications/unread-count',
          query: any(named: 'query'),
          parse: any(named: 'parse'),
        )).thenAnswer((invocation) async {
      final parse = invocation.namedArguments[#parse] as int Function(Object?);
      return parse({'unreadCount': 7});
    });

    when(() => apiClient.post<int>(
          '/notifications/read-all',
          body: any(named: 'body'),
          parse: any(named: 'parse'),
        )).thenAnswer((invocation) async {
      final parse = invocation.namedArguments[#parse] as int Function(Object?);
      return parse({'updatedCount': 7});
    });

    when(() => apiClient.get<AppNotification>(
          '/notifications/notif_1',
          parse: any(named: 'parse'),
        )).thenAnswer((invocation) async {
      final parse =
          invocation.namedArguments[#parse] as AppNotification Function(Object?);
      return parse(sampleJson);
    });

    when(() => apiClient.patch<AppNotification>(
          '/notifications/notif_1',
          body: {'read': true},
          parse: any(named: 'parse'),
        )).thenAnswer((invocation) async {
      final parse =
          invocation.namedArguments[#parse] as AppNotification Function(Object?);
      return parse({...sampleJson, 'read': true});
    });

    expect(await repo.unreadCount(), 7);
    expect(await repo.markAllRead(), 7);
    expect((await repo.get('notif_1')).notificationId, 'notif_1');
    expect((await repo.setRead('notif_1', true)).read, isTrue);
  });
}
