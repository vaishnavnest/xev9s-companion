import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/realtime_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import 'notifications_mutations_helper.dart';
import 'notifications_pagination_helper.dart';
import 'notifications_state.dart';

export 'notifications_state.dart';

/// AsyncNotifier managing paginated notifications, filters, optimistic read
/// mutations, and realtime inserts/resyncs (UC-08).
class NotificationsNotifier extends AsyncNotifier<NotificationsState> {
  NotificationRepository? _repository;
  late NotificationsMutationsCoordinator _mutations;
  bool _isFetchingPage = false;

  bool get _isAuthenticated =>
      ref.read(authControllerProvider) is AuthAuthenticated;

  NotificationsState? _getData() => state.asData?.value;
  void _setData(NotificationsState next) => state = AsyncData(next);

  String? _vehicleIdFor(NotificationsFilters filters) =>
      filters.currentVehicleOnly ? ref.read(selectedVehicleProvider) : null;

  @override
  FutureOr<NotificationsState> build() async {
    _repository = ref.watch(notificationRepositoryProvider);
    _mutations = NotificationsMutationsCoordinator(
      ref: ref,
      getRepository: () => _repository,
      getState: _getData,
      setState: _setData,
    );
    final authState = ref.watch(authControllerProvider);
    if (authState is! AuthAuthenticated) {
      return const NotificationsState(hasMore: false);
    }

    ref.listen<String?>(selectedVehicleProvider, (prev, next) {
      if (prev == next) return;
      final current = _getData();
      if (current != null && current.filters.currentVehicleOnly) {
        loadFirstPage();
      }
    });

    ref.listen<AsyncValue<RealtimeEvent>>(realtimeEventsProvider, (prev, next) {
      next.whenData(_handleRealtimeEvent);
    });

    ref.listen<AsyncValue<void>>(realtimeResyncProvider, (prev, next) {
      next.whenData((_) => _resyncFirstPage());
    });

    final initialFilters = _getData()?.filters ?? const NotificationsFilters();
    return fetchNotificationsPage(
      repository: _repository!,
      page: 1,
      filters: initialFilters,
      selectedVehicleId: _vehicleIdFor(initialFilters),
    );
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    final incoming = parseRealtimeNotification(event);
    final current = _getData();
    if (incoming == null || current == null) return;
    if (!matchesNotificationFilters(
      incoming,
      current.filters,
      ref.read(selectedVehicleProvider),
    )) {
      return;
    }
    final updated = insertNotificationSorted(current.items, incoming);
    if (identical(updated, current.items)) return;
    _setData(
      current.copyWith(
        items: updated,
        liveInsertCount: current.liveInsertCount + 1,
      ),
    );
  }

  /// Loads the first page using current filters.
  Future<void> loadFirstPage() async {
    if (!_isAuthenticated) return;
    await setFilters(_getData()?.filters ?? const NotificationsFilters());
  }

  /// Refreshes the first page while keeping existing items visible (no spinner flash).
  Future<void> refresh() async {
    if (!_isAuthenticated) return;
    final current = _getData();
    if (current == null) {
      await loadFirstPage();
      return;
    }
    _setData(
      await refreshNotificationsFirstPage(
        repository: _repository!,
        current: current,
        selectedVehicleId: _vehicleIdFor(current.filters),
      ),
    );
  }

  Future<void> _resyncFirstPage() async {
    if (!_isAuthenticated) return;
    final current = _getData();
    if (current == null) return;
    final next = await resyncNotificationsFirstPage(
      repository: _repository!,
      current: current,
      selectedVehicleId: _vehicleIdFor(current.filters),
    );
    if (next != null) _setData(next);
  }

  /// Loads the next page and appends unique items.
  Future<void> loadMore() async {
    final current = _getData();
    if (current == null ||
        _isFetchingPage ||
        current.isLoadingMore ||
        !current.hasMore) {
      return;
    }
    _isFetchingPage = true;
    _setData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      _setData(
        await loadNextNotificationsPage(
          repository: _repository!,
          current: current,
          selectedVehicleId: _vehicleIdFor(current.filters),
        ),
      );
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Updates filters, resets pagination, and loads the first page.
  Future<void> setFilters(NotificationsFilters filters) async {
    if (!_isAuthenticated) return;
    state = const AsyncLoading<NotificationsState>();
    state = await AsyncValue.guard(
      () => fetchNotificationsPage(
        repository: _repository!,
        page: 1,
        filters: filters,
        selectedVehicleId: _vehicleIdFor(filters),
      ),
    );
  }

  /// Clears all active filters and reloads the first page.
  Future<void> clearFilters() => setFilters(const NotificationsFilters());

  /// Optimistically sets read state for [id]; rolls back on failure.
  Future<bool> setRead(String id, bool read) => _mutations.setRead(id, read);

  Future<bool> markRead(String id) => setRead(id, true);
  Future<bool> markUnread(String id) => setRead(id, false);

  /// Updates an item's read status in-place if present in the list (used by detail).
  void syncItemReadState(AppNotification updated) {
    final next = syncNotificationItemReadState(_getData(), updated);
    if (next != null) _setData(next);
  }

  /// Marks all notifications as read. Returns updatedCount on success, or null on failure.
  Future<int?> markAllRead() => _mutations.markAllRead();

  /// Resets list state (e.g. on logout).
  void reset() => state = const AsyncData(NotificationsState(hasMore: false));

  /// Optimistically deletes a single notification by [id]; rolls back on failure.
  Future<bool> deleteNotification(String id) =>
      _mutations.deleteNotification(id);

  /// Optimistically deletes multiple notifications by [ids]; rolls back on failure.
  Future<int?> deleteSelected(List<String> ids) =>
      _mutations.deleteSelected(ids);
}

/// Provider for [NotificationsNotifier].
final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, NotificationsState>(
      NotificationsNotifier.new,
    );
