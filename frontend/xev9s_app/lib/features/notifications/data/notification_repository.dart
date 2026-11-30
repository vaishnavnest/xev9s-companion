import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';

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
    final resolvedPageSize = pageSize ?? AppConstants.notificationsPageSize;
    final query = <String, dynamic>{
      'page': page ?? 1,
      'page_size': resolvedPageSize,
      'sort': '-occurredAt',
    };

    if (vehicleId != null && vehicleId.isNotEmpty) {
      query['vehicle_id'] = vehicleId;
    }
    if (read != null) {
      query['is_read'] = read;
    }
    if (category != null && category != NotificationCategory.unknown) {
      query['category'] = category.toApi();
    }
    if (from != null && from.isNotEmpty) {
      query['from'] = from;
    }
    if (to != null && to.isNotEmpty) {
      query['to'] = to;
    }

    return apiClient.get<PagedResult<AppNotification>>(
      '/notifications',
      query: query,
      parse: (json) {
        List<dynamic> rawItems;
        Pagination? pagination;

        if (json is List) {
          rawItems = json;
        } else if (json is Map<String, dynamic>) {
          final listField =
              json['notifications'] ?? json['items'] ?? json['data'];
          if (listField is! List) {
            throw const FormatException(
              'Expected notifications/items list in paginated response',
            );
          }
          rawItems = listField;
          final rawPagination = json['pagination'];
          if (rawPagination is Map<String, dynamic>) {
            pagination = _parsePagination(rawPagination);
          }
        } else {
          throw FormatException(
            'Expected JSON map or list for notifications, got ${json.runtimeType}',
          );
        }

        final items = rawItems
            .map((item) {
              if (item is! Map<String, dynamic>) {
                throw const FormatException(
                  'Expected JSON map for AppNotification',
                );
              }
              return AppNotification.fromJson(item);
            })
            .toList(growable: false);

        return PagedResult<AppNotification>(items: items, pagination: pagination);
      },
    );
  }

  @override
  Future<int> unreadCount({String? vehicleId}) async {
    final query = <String, dynamic>{};
    if (vehicleId != null && vehicleId.isNotEmpty) {
      query['vehicle_id'] = vehicleId;
    }

    try {
      return await apiClient.get<int>(
        '/notifications/unread-count',
        query: query.isEmpty ? null : query,
        parse: (json) {
          if (json is! Map<String, dynamic>) {
            throw const FormatException('Expected JSON map for unreadCount');
          }
          final count = json['unreadCount'] ?? json['unread_count'];
          if (count is! num) {
            throw const FormatException('Missing unreadCount field');
          }
          return count.toInt().clamp(0, 1 << 30);
        },
      );
    } on AppError catch (e) {
      if (e.httpStatus == 404 || e.code == ApiErrorCode.notFound) {
        final paged = await list(
          vehicleId: vehicleId,
          read: false,
          page: 1,
          pageSize: 1,
        );
        return (paged.pagination?.totalItems ?? paged.items.length)
            .clamp(0, 1 << 30);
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
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for markAllRead');
        }
        final count = json['updatedCount'] ?? json['updated_count'];
        if (count is! num) {
          throw const FormatException('Missing updatedCount field');
        }
        return count.toInt().clamp(0, 1 << 30);
      },
    );
  }

  @override
  Future<AppNotification> get(String id) async {
    final encodedId = Uri.encodeComponent(id);
    return apiClient.get<AppNotification>(
      '/notifications/$encodedId',
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON map for AppNotification');
        }
        return AppNotification.fromJson(json);
      },
    );
  }

  @override
  Future<AppNotification> setRead(String id, bool read) async {
    final encodedId = Uri.encodeComponent(id);
    try {
      return await apiClient.patch<AppNotification>(
        '/notifications/$encodedId',
        body: {'read': read},
        parse: (json) {
          if (json is! Map<String, dynamic>) {
            throw const FormatException('Expected JSON map for AppNotification');
          }
          return AppNotification.fromJson(json);
        },
      );
    } on AppError catch (e) {
      if (read &&
          (e.httpStatus == 404 ||
              e.httpStatus == 405 ||
              e.code == ApiErrorCode.notFound)) {
        return apiClient.patch<AppNotification>(
          '/notifications/$encodedId/read',
          parse: (json) {
            if (json is! Map<String, dynamic>) {
              throw const FormatException(
                'Expected JSON map for AppNotification',
              );
            }
            return AppNotification.fromJson(json);
          },
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> delete(String id) async {
    final encodedId = Uri.encodeComponent(id);
    await apiClient.delete<void>(
      '/notifications/$encodedId',
      parse: (_) {},
    );
  }

  @override
  Future<int> deleteMany(List<String> ids) async {
    return apiClient.post<int>(
      '/notifications/delete',
      body: {'notificationIds': ids},
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          return ids.length;
        }
        final count = json['deletedCount'] ?? json['deleted_count'];
        if (count is num) return count.toInt().clamp(0, 1 << 30);
        return ids.length;
      },
    );
  }

  static Pagination _parsePagination(Map<String, dynamic> json) {
    return Pagination(
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: ((json['pageSize'] ?? json['page_size']) as num?)?.toInt() ??
          AppConstants.notificationsPageSize,
      totalItems:
          ((json['totalItems'] ?? json['total_items']) as num?)?.toInt() ?? 0,
      totalPages:
          ((json['totalPages'] ?? json['total_pages']) as num?)?.toInt() ?? 1,
    );
  }
}

/// Riverpod provider for [NotificationRepository]. Overridable in tests.
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ApiNotificationRepository(apiClient: apiClient);
});
