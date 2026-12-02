import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';
import 'notification_response_parser.dart';

/// Abstract contract for in-app notifications operations (UC-08).
abstract class NotificationRepository {
  Future<PagedResult<AppNotification>> list({
    String? vehicleId,
    bool? read,
    NotificationCategory? category,
    String? from,
    String? to,
    int? page,
    int? pageSize,
  });

  Future<int> unreadCount({String? vehicleId});

  Future<int> markAllRead({String? vehicleId});

  Future<AppNotification> get(String id);

  Future<AppNotification> setRead(String id, bool read);

  Future<void> delete(String id);

  Future<int> deleteMany(List<String> ids);
}

/// Production implementation of [NotificationRepository] backed by [ApiClient].
/// Never logs request or response bodies.
class ApiNotificationRepository implements NotificationRepository {
  ApiNotificationRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<PagedResult<AppNotification>> list({
    String? vehicleId,
    bool? read,
    NotificationCategory? category,
    String? from,
    String? to,
    int? page,
    int? pageSize,
  }) async {
    final query = buildNotificationListQuery(
      vehicleId: vehicleId,
      read: read,
      category: category,
      from: from,
      to: to,
      page: page,
      pageSize: pageSize,
    );
    return apiClient.get<PagedResult<AppNotification>>(
      '/notifications',
      query: query,
      parse: parseNotificationListResult,
    );
  }

  @override
  Future<int> unreadCount({String? vehicleId}) async {
    final query = <String, dynamic>{
      if (vehicleId != null && vehicleId.isNotEmpty) 'vehicle_id': vehicleId,
    };

    try {
      return await apiClient.get<int>(
        '/notifications/unread-count',
        query: query.isEmpty ? null : query,
        parse: (json) => parseNotificationCount(
          json,
          camelKey: 'unreadCount',
          snakeKey: 'unread_count',
          contextName: 'unreadCount',
        ),
      );
    } on AppError catch (e) {
      if (e.httpStatus == 404 || e.code == ApiErrorCode.notFound) {
        final paged = await list(
          vehicleId: vehicleId,
          read: false,
          page: 1,
          pageSize: 1,
        );
        return (paged.pagination?.totalItems ?? paged.items.length).clamp(
          0,
          1 << 30,
        );
      }
      rethrow;
    }
  }

  @override
  Future<int> markAllRead({String? vehicleId}) async {
    final body = <String, dynamic>{
      if (vehicleId != null && vehicleId.isNotEmpty) 'vehicleId': vehicleId,
    };

    return apiClient.post<int>(
      '/notifications/read-all',
      body: body,
      parse: (json) => parseNotificationCount(
        json,
        camelKey: 'updatedCount',
        snakeKey: 'updated_count',
        contextName: 'markAllRead',
      ),
    );
  }

  @override
  Future<AppNotification> get(String id) async {
    final encodedId = Uri.encodeComponent(id);
    return apiClient.get<AppNotification>(
      '/notifications/$encodedId',
      parse: parseNotificationObject,
    );
  }

  @override
  Future<AppNotification> setRead(String id, bool read) async {
    final encodedId = Uri.encodeComponent(id);
    try {
      return await apiClient.patch<AppNotification>(
        '/notifications/$encodedId',
        body: {'read': read},
        parse: parseNotificationObject,
      );
    } on AppError catch (e) {
      if (read &&
          (e.httpStatus == 404 ||
              e.httpStatus == 405 ||
              e.code == ApiErrorCode.notFound)) {
        return apiClient.patch<AppNotification>(
          '/notifications/$encodedId/read',
          parse: parseNotificationObject,
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> delete(String id) async {
    final encodedId = Uri.encodeComponent(id);
    await apiClient.delete<void>('/notifications/$encodedId', parse: (_) {});
  }

  @override
  Future<int> deleteMany(List<String> ids) async {
    return apiClient.post<int>(
      '/notifications/delete',
      body: {'notificationIds': ids},
      parse: (json) {
        if (json is! Map<String, dynamic>) return ids.length;
        final count = json['deletedCount'] ?? json['deleted_count'];
        if (count is num) return count.toInt().clamp(0, 1 << 30);
        return ids.length;
      },
    );
  }
}

/// Riverpod provider for [NotificationRepository]. Overridable in tests.
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ApiNotificationRepository(apiClient: apiClient);
});
