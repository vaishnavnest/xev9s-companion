import 'package:equatable/equatable.dart';

import '../../vehicles/domain/realtime_event.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';

/// Filter criteria for the notifications list (UC-08).
class NotificationsFilters extends Equatable {
  const NotificationsFilters({
    this.unreadOnly = false,
    this.category,
    this.currentVehicleOnly = false,
  });

  final bool unreadOnly;
  final NotificationCategory? category;
  final bool currentVehicleOnly;

  bool get hasActiveFilters =>
      unreadOnly || category != null || currentVehicleOnly;

  NotificationsFilters copyWith({
    bool? unreadOnly,
    NotificationCategory? category,
    bool clearCategory = false,
    bool? currentVehicleOnly,
  }) {
    return NotificationsFilters(
      unreadOnly: unreadOnly ?? this.unreadOnly,
      category: clearCategory ? null : (category ?? this.category),
      currentVehicleOnly: currentVehicleOnly ?? this.currentVehicleOnly,
    );
  }

  @override
  List<Object?> get props => [unreadOnly, category, currentVehicleOnly];
}

/// Paginated state for the notifications list (UC-08).
class NotificationsState extends Equatable {
  const NotificationsState({
    this.items = const <AppNotification>[],
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.filters = const NotificationsFilters(),
    this.error,
    this.liveInsertCount = 0,
  });

  final List<AppNotification> items;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final NotificationsFilters filters;
  final Object? error;
  final int liveInsertCount;

  NotificationsState copyWith({
    List<AppNotification>? items,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    NotificationsFilters? filters,
    Object? error,
    bool clearError = false,
    int? liveInsertCount,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      filters: filters ?? this.filters,
      error: clearError ? null : (error ?? this.error),
      liveInsertCount: liveInsertCount ?? this.liveInsertCount,
    );
  }

  @override
  List<Object?> get props => [
    items,
    page,
    hasMore,
    isLoadingMore,
    filters,
    error,
    liveInsertCount,
  ];
}

/// Pure helper to insert a live notification in descending `occurredAt` order
/// without duplicating by `notificationId`.
List<AppNotification> insertNotificationSorted(
  List<AppNotification> existing,
  AppNotification incoming,
) {
  if (existing.any((n) => n.notificationId == incoming.notificationId)) {
    return existing;
  }
  final updated = List<AppNotification>.from(existing);
  final insertIdx = updated.indexWhere(
    (n) => n.occurredAt.isBefore(incoming.occurredAt),
  );
  if (insertIdx == -1) {
    updated.add(incoming);
  } else {
    updated.insert(insertIdx, incoming);
  }
  return List<AppNotification>.unmodifiable(updated);
}

/// Pure helper to merge a refreshed first page with existing later-page items,
/// de-duplicating by `notificationId` while preserving order.
List<AppNotification> mergeFirstPageNotifications(
  List<AppNotification> firstPageItems,
  List<AppNotification> existingItems,
) {
  final seenIds = <String>{
    for (final item in firstPageItems) item.notificationId,
  };
  final merged = <AppNotification>[...firstPageItems];
  for (final item in existingItems) {
    if (seenIds.add(item.notificationId)) {
      merged.add(item);
    }
  }
  return List<AppNotification>.unmodifiable(merged);
}

List<AppNotification> appendUniqueNotifications(
  List<AppNotification> existing,
  List<AppNotification> fetched,
) {
  final seenIds = <String>{for (final item in existing) item.notificationId};
  return List<AppNotification>.unmodifiable([
    ...existing,
    for (final item in fetched)
      if (seenIds.add(item.notificationId)) item,
  ]);
}

bool matchesNotificationFilters(
  AppNotification n,
  NotificationsFilters filters,
  String? selectedVehicleId,
) {
  if (filters.unreadOnly && n.read) return false;
  if (filters.category != null && n.category != filters.category) return false;
  if (filters.currentVehicleOnly &&
      selectedVehicleId != null &&
      selectedVehicleId.isNotEmpty &&
      n.vehicleId != selectedVehicleId) {
    return false;
  }
  return true;
}

AppNotification? parseRealtimeNotification(RealtimeEvent event) {
  if (event.type != RealtimeEventType.notificationCreated) return null;
  final raw = event.rawData;
  if (raw == null) return null;
  try {
    return AppNotification.fromJson(raw);
  } catch (_) {
    return null;
  }
}

NotificationsState? syncNotificationItemReadState(
  NotificationsState? current,
  AppNotification updated,
) {
  if (current == null) return null;
  final idx = current.items.indexWhere(
    (n) => n.notificationId == updated.notificationId,
  );
  if (idx == -1) return null;
  final updatedItems = List<AppNotification>.from(current.items);
  updatedItems[idx] = updated;
  return current.copyWith(items: List.unmodifiable(updatedItems));
}
