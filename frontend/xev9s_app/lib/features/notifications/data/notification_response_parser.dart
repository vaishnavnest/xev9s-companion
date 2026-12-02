import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_response.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';

/// Builds query parameters for `GET /notifications`.
Map<String, dynamic> buildNotificationListQuery({
  String? vehicleId,
  bool? read,
  NotificationCategory? category,
  String? from,
  String? to,
  int? page,
  int? pageSize,
}) {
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
  return query;
}

/// Parses a paginated notifications response into a [PagedResult].
PagedResult<AppNotification> parseNotificationListResult(Object? json) {
  List<dynamic> rawItems;
  Pagination? pagination;

  if (json is List) {
    rawItems = json;
  } else if (json is Map<String, dynamic>) {
    final listField = json['notifications'] ?? json['items'] ?? json['data'];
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

  final items = rawItems.map(parseNotificationObject).toList(growable: false);
  return PagedResult<AppNotification>(items: items, pagination: pagination);
}

/// Parses a single [AppNotification] JSON object.
AppNotification parseNotificationObject(Object? json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('Expected JSON map for AppNotification');
  }
  return AppNotification.fromJson(json);
}

/// Parses a non-negative integer count field from a JSON map.
int parseNotificationCount(
  Object? json, {
  required String camelKey,
  required String snakeKey,
  required String contextName,
}) {
  if (json is! Map<String, dynamic>) {
    throw FormatException('Expected JSON map for $contextName');
  }
  final count = json[camelKey] ?? json[snakeKey];
  if (count is! num) {
    throw FormatException('Missing $camelKey field');
  }
  return count.toInt().clamp(0, 1 << 30);
}

Pagination _parsePagination(Map<String, dynamic> json) {
  return Pagination(
    page: (json['page'] as num?)?.toInt() ?? 1,
    pageSize:
        ((json['pageSize'] ?? json['page_size']) as num?)?.toInt() ??
        AppConstants.notificationsPageSize,
    totalItems:
        ((json['totalItems'] ?? json['total_items']) as num?)?.toInt() ?? 0,
    totalPages:
        ((json['totalPages'] ?? json['total_pages']) as num?)?.toInt() ?? 1,
  );
}
