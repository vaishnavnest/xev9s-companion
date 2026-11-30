import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_response.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';
import 'unread_count_provider.dart';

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

/// AsyncNotifier managing paginated notifications, filters, optimistic read
/// mutations, and realtime inserts/resyncs (UC-08).
class NotificationsNotifier extends AsyncNotifier<NotificationsState> {
  NotificationRepository? _repository;
  bool _isFetchingPage = false;

  @override
  FutureOr<NotificationsState> build() async {
    _repository = ref.watch(notificationRepositoryProvider);
    final authState = ref.watch(authControllerProvider);

    if (authState is! AuthAuthenticated) {
      return const NotificationsState(hasMore: false);
    }

    // Reload only when currentVehicleOnly is active and selected vehicle changes.
    ref.listen<String?>(selectedVehicleProvider, (prev, next) {
      if (prev == next) return;
      final current = state.asData?.value;
      if (current != null && current.filters.currentVehicleOnly) {
        loadFirstPage();
      }
    });

    // Live notification.created inserts.
    ref.listen<AsyncValue<RealtimeEvent>>(realtimeEventsProvider, (prev, next) {
      next.whenData(_handleRealtimeEvent);
    });

    // Resync refreshes first page and merges by ID.
    ref.listen<AsyncValue<void>>(realtimeResyncProvider, (prev, next) {
      next.whenData((_) => _resyncFirstPage());
    });

    final initialFilters =
        state.asData?.value.filters ?? const NotificationsFilters();
    return _fetchPage(page: 1, filters: initialFilters);
  }

  bool _matchesFilters(
    AppNotification n,
    NotificationsFilters filters,
    String? selectedVehicleId,
  ) {
    if (filters.unreadOnly && n.read) return false;
    if (filters.category != null && n.category != filters.category) {
      return false;
    }
    if (filters.currentVehicleOnly &&
        selectedVehicleId != null &&
        selectedVehicleId.isNotEmpty &&
        n.vehicleId != selectedVehicleId) {
      return false;
    }
    return true;
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    if (event.type != RealtimeEventType.notificationCreated) return;
    final raw = event.rawData;
    if (raw == null) return;

    final AppNotification incoming;
    try {
      incoming = AppNotification.fromJson(raw);
    } catch (_) {
      return;
    }

    final current = state.asData?.value;
    if (current == null) return;

    final selectedVehicleId = ref.read(selectedVehicleProvider);
    if (!_matchesFilters(incoming, current.filters, selectedVehicleId)) return;

    final updated = insertNotificationSorted(current.items, incoming);
    if (identical(updated, current.items)) return;

    state = AsyncData(
      current.copyWith(
        items: updated,
        liveInsertCount: current.liveInsertCount + 1,
      ),
    );
  }

  Future<NotificationsState> _fetchPage({
    required int page,
    required NotificationsFilters filters,
  }) async {
    final repo = _repository!;
    final selectedVehicleId =
        filters.currentVehicleOnly ? ref.read(selectedVehicleProvider) : null;

    final PagedResult<AppNotification> result = await repo.list(
      vehicleId: selectedVehicleId,
      read: filters.unreadOnly ? false : null,
      category: filters.category,
      page: page,
      pageSize: AppConstants.notificationsPageSize,
    );

    final pagination = result.pagination;
    final hasMore = pagination != null
        ? page < pagination.totalPages
        : result.items.length >= AppConstants.notificationsPageSize;

    return NotificationsState(
      items: List<AppNotification>.unmodifiable(result.items),
      page: page,
      hasMore: hasMore,
      isLoadingMore: false,
      filters: filters,
    );
  }

  /// Loads the first page using current filters.
  Future<void> loadFirstPage() async {
    final authState = ref.read(authControllerProvider);
    if (authState is! AuthAuthenticated) return;

    final filters = state.asData?.value.filters ?? const NotificationsFilters();
    state = const AsyncLoading<NotificationsState>();
    state = await AsyncValue.guard(
      () => _fetchPage(page: 1, filters: filters),
    );
  }

  /// Refreshes the first page while keeping existing items visible (no spinner flash).
  Future<void> refresh() async {
    final authState = ref.read(authControllerProvider);
    if (authState is! AuthAuthenticated) return;
    final current = state.asData?.value;
    if (current == null) {
      await loadFirstPage();
      return;
    }

    try {
      final refreshed = await _fetchPage(page: 1, filters: current.filters);
      state = AsyncData(
        refreshed.copyWith(liveInsertCount: current.liveInsertCount),
      );
    } catch (e) {
      state = AsyncData(current.copyWith(error: e));
    }
  }

  /// Resyncs the first page and merges with any already-loaded later pages.
  Future<void> _resyncFirstPage() async {
    final authState = ref.read(authControllerProvider);
    if (authState is! AuthAuthenticated) return;
    final current = state.asData?.value;
    if (current == null) return;

    try {
      final firstPage = await _fetchPage(page: 1, filters: current.filters);
      final merged = mergeFirstPageNotifications(
        firstPage.items,
        current.items,
      );
      final hasMore = current.page > 1 ? current.hasMore : firstPage.hasMore;
      state = AsyncData(
        current.copyWith(
          items: merged,
          hasMore: hasMore,
          clearError: true,
        ),
      );
    } catch (_) {
      // Keep current state on background resync failure.
    }
  }

  /// Loads the next page and appends unique items.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null ||
        _isFetchingPage ||
        current.isLoadingMore ||
        !current.hasMore) {
      return;
    }

    _isFetchingPage = true;
    state = AsyncData(
      current.copyWith(isLoadingMore: true, clearError: true),
    );

    try {
      final nextPage = current.page + 1;
      final fetched = await _fetchPage(page: nextPage, filters: current.filters);

      final seenIds = <String>{
        for (final item in current.items) item.notificationId,
      };
      final appended = <AppNotification>[
        ...current.items,
        for (final item in fetched.items)
          if (seenIds.add(item.notificationId)) item,
      ];

      state = AsyncData(
        current.copyWith(
          items: List<AppNotification>.unmodifiable(appended),
          page: nextPage,
          hasMore: fetched.hasMore,
          isLoadingMore: false,
          clearError: true,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(isLoadingMore: false, error: e),
      );
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Updates filters, resets pagination, and loads the first page.
  Future<void> setFilters(NotificationsFilters filters) async {
    final authState = ref.read(authControllerProvider);
    if (authState is! AuthAuthenticated) return;

    state = const AsyncLoading<NotificationsState>();
    state = await AsyncValue.guard(
      () => _fetchPage(page: 1, filters: filters),
    );
  }

  /// Clears all active filters and reloads the first page.
  Future<void> clearFilters() => setFilters(const NotificationsFilters());

  /// Optimistically sets read state for [id]; rolls back both list item and
  /// [unreadCountProvider] on failure. Returns `true` on success, `false` on error.
  Future<bool> setRead(String id, bool read) async {
    final repo = _repository;
    if (repo == null) return false;

    final current = state.asData?.value;
    final existingIdx =
        current?.items.indexWhere((n) => n.notificationId == id) ?? -1;
    final previousItem = existingIdx != -1 ? current!.items[existingIdx] : null;
    final didChangeState =
        previousItem == null ? true : previousItem.read != read;

    if (previousItem != null && didChangeState) {
      final updatedItems = List<AppNotification>.from(current!.items);
      updatedItems[existingIdx] = previousItem.copyWith(read: read);
      state = AsyncData(
        current.copyWith(items: List<AppNotification>.unmodifiable(updatedItems)),
      );
    }

    if (didChangeState) {
      ref
          .read(unreadCountProvider.notifier)
          .applyOptimisticDelta(read ? -1 : 1);
    }

    try {
      final serverItem = await repo.setRead(id, read);
      final latest = state.asData?.value;
      if (latest != null) {
        final idx = latest.items.indexWhere((n) => n.notificationId == id);
        if (idx != -1) {
          final updatedItems = List<AppNotification>.from(latest.items);
          updatedItems[idx] = serverItem;
          state = AsyncData(
            latest.copyWith(
              items: List<AppNotification>.unmodifiable(updatedItems),
            ),
          );
        }
      }
      return true;
    } catch (_) {
      // Roll back optimistic item change and unread count.
      final latest = state.asData?.value;
      if (latest != null && previousItem != null && didChangeState) {
        final idx = latest.items.indexWhere((n) => n.notificationId == id);
        if (idx != -1) {
          final rolledBack = List<AppNotification>.from(latest.items);
          rolledBack[idx] = previousItem;
          state = AsyncData(
            latest.copyWith(
              items: List<AppNotification>.unmodifiable(rolledBack),
            ),
          );
        }
      }
      if (didChangeState) {
        ref
            .read(unreadCountProvider.notifier)
            .applyOptimisticDelta(read ? 1 : -1);
      }
      return false;
    }
  }

  Future<bool> markRead(String id) => setRead(id, true);
  Future<bool> markUnread(String id) => setRead(id, false);

  /// Updates an item's read status in-place if present in the list (used by detail).
  void syncItemReadState(AppNotification updated) {
    final current = state.asData?.value;
    if (current == null) return;
    final idx = current.items.indexWhere(
      (n) => n.notificationId == updated.notificationId,
    );
    if (idx == -1) return;
    final updatedItems = List<AppNotification>.from(current.items);
    updatedItems[idx] = updated;
    state = AsyncData(
      current.copyWith(items: List<AppNotification>.unmodifiable(updatedItems)),
    );
  }

  /// Marks all notifications as read. Returns updatedCount on success, or null on failure.
  Future<int?> markAllRead() async {
    final repo = _repository;
    if (repo == null) return null;

    final current = state.asData?.value;
    final previousItems = current?.items;
    final previousUnread = ref.read(unreadCountProvider);
    final vehicleId = (current?.filters.currentVehicleOnly ?? false)
        ? ref.read(selectedVehicleProvider)
        : null;

    if (current != null) {
      final allRead = current.items
          .map((n) => n.read ? n : n.copyWith(read: true))
          .toList(growable: false);
      state = AsyncData(current.copyWith(items: allRead));
    }
    if (vehicleId == null) {
      ref.read(unreadCountProvider.notifier).setCount(0);
    }

    try {
      final updatedCount = await repo.markAllRead(vehicleId: vehicleId);
      if (vehicleId == null) {
        ref.read(unreadCountProvider.notifier).setCount(0);
      } else {
        await ref.read(unreadCountProvider.notifier).reconcile();
      }
      return updatedCount;
    } catch (_) {
      final latest = state.asData?.value;
      if (latest != null && previousItems != null) {
        state = AsyncData(latest.copyWith(items: previousItems));
      }
      ref.read(unreadCountProvider.notifier).setCount(previousUnread);
      return null;
    }
  }

  /// Resets list state (e.g. on logout).
  void reset() {
    state = const AsyncData(NotificationsState(hasMore: false));
  }

  /// Optimistically deletes a single notification by [id]; rolls back on failure.
  Future<bool> deleteNotification(String id) async {
    final repo = _repository;
    if (repo == null) return false;

    final current = state.asData?.value;
    if (current == null) return false;

    final idx = current.items.indexWhere((n) => n.notificationId == id);
    if (idx == -1) return false;

    final removed = current.items[idx];
    final updatedItems = List<AppNotification>.from(current.items)..removeAt(idx);
    state = AsyncData(
      current.copyWith(items: List<AppNotification>.unmodifiable(updatedItems)),
    );

    if (!removed.read) {
      ref.read(unreadCountProvider.notifier).applyOptimisticDelta(-1);
    }

    try {
      await repo.delete(id);
      return true;
    } catch (_) {
      final latest = state.asData?.value;
      if (latest != null) {
        final restored = List<AppNotification>.from(latest.items);
        final insertAt = idx.clamp(0, restored.length);
        restored.insert(insertAt, removed);
        state = AsyncData(
          latest.copyWith(items: List<AppNotification>.unmodifiable(restored)),
        );
      }
      if (!removed.read) {
        ref.read(unreadCountProvider.notifier).applyOptimisticDelta(1);
      }
      return false;
    }
  }

  /// Optimistically deletes multiple notifications by [ids]; rolls back on failure.
  Future<int?> deleteSelected(List<String> ids) async {
    final repo = _repository;
    if (repo == null || ids.isEmpty) return null;

    final current = state.asData?.value;
    if (current == null) return null;

    final idSet = ids.toSet();
    final previousItems = current.items;
    final unreadRemoved = previousItems
        .where((n) => idSet.contains(n.notificationId) && !n.read)
        .length;

    final remaining = previousItems
        .where((n) => !idSet.contains(n.notificationId))
        .toList(growable: false);

    state = AsyncData(current.copyWith(items: remaining));
    if (unreadRemoved > 0) {
      ref.read(unreadCountProvider.notifier).applyOptimisticDelta(-unreadRemoved);
    }

    try {
      final deletedCount = await repo.deleteMany(ids);
      return deletedCount;
    } catch (_) {
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(items: previousItems));
      }
      if (unreadRemoved > 0) {
        ref.read(unreadCountProvider.notifier).applyOptimisticDelta(unreadRemoved);
      }
      return null;
    }
  }
}

/// Provider for [NotificationsNotifier].
final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, NotificationsState>(
  NotificationsNotifier.new,
);
