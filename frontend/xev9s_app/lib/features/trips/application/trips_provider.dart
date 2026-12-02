import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/trip_repository.dart';
import '../domain/route_utils.dart';
import '../domain/trip_status.dart';
import 'trips_pagination_helper.dart';
import 'trips_state.dart';

export 'trips_state.dart';

/// AsyncNotifier managing paginated trip history, filters, and auto-refresh.
class TripsNotifier extends AsyncNotifier<TripsState> {
  TripRepository? _repository;
  String? _currentVehicleId;
  bool _isFetchingPage = false;
  bool _isScreenVisible = false;
  final TripsOngoingRefreshTimer _ongoingTimer = TripsOngoingRefreshTimer();

  @override
  FutureOr<TripsState> build() async {
    _repository = ref.watch(tripRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final authState = ref.watch(authControllerProvider);
    _currentVehicleId = vehicleId;
    _ongoingTimer.cancel();
    ref.onDispose(_ongoingTimer.cancel);
    registerTripsListeners(
      ref,
      getCurrentVehicleId: () => _currentVehicleId,
      onRefresh: refresh,
    );

    if (authState is! AuthAuthenticated ||
        vehicleId == null ||
        vehicleId.isEmpty) {
      debugPrint(
        '[TripsNotifier] build skipped: unauthenticated or no vehicle selected',
      );
      return const TripsState(hasMore: false);
    }

    final initial = await _fetchFirstPage(vehicleId);
    debugPrint('[TripsNotifier] build loaded ${initial.items.length} trips');
    _syncOngoingTimer(initial);
    return initial;
  }

  /// Marks whether the trips list screen is currently visible so ongoing
  /// auto-refresh only runs while the user is viewing the screen.
  void setScreenVisible(bool visible) {
    if (_isScreenVisible == visible) return;
    _isScreenVisible = visible;
    final current = state.asData?.value;
    if (current != null) {
      _syncOngoingTimer(current);
    } else if (!visible) {
      _ongoingTimer.cancel();
    }
  }

  Future<TripsState> _fetchFirstPage(
    String vehicleId, {
    TripStatus? statusFilter,
    TripDateRange? dateRange,
  }) async {
    _isFetchingPage = true;
    try {
      final paged = await fetchTripsPage(
        repository: _repository!,
        vehicleId: vehicleId,
        page: 1,
        statusFilter: statusFilter,
        dateRange: dateRange,
      );
      return buildFirstTripsPageState(
        paged,
        statusFilter: statusFilter,
        dateRange: dateRange,
      );
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Loads or reloads the first page (used by pull-to-refresh and auto-refresh).
  Future<void> loadFirstPage() => refresh();

  /// Pull-to-refresh / auto-refresh: keeps previous items visible without spinner flash.
  Future<void> refresh() async {
    final vehicleId = _currentVehicleId;
    if (vehicleId == null || vehicleId.isEmpty) return;
    if (ref.read(authControllerProvider) is! AuthAuthenticated) return;
    if (_isFetchingPage) return;
    final current = state.asData?.value;
    await _runFirstPageLoad(
      vehicleId,
      statusFilter: current?.statusFilter,
      dateRange: current?.dateRange,
      fallbackState: current,
    );
  }

  Future<void> _runFirstPageLoad(
    String? vehicleId, {
    TripStatus? statusFilter,
    TripDateRange? dateRange,
    TripsState? fallbackState,
  }) async {
    if (vehicleId == null || vehicleId.isEmpty) return;
    // ignore: invalid_use_of_internal_member
    state = const AsyncLoading<TripsState>().copyWithPrevious(state);
    try {
      final fresh = await _fetchFirstPage(
        vehicleId,
        statusFilter: statusFilter,
        dateRange: dateRange,
      );
      if (!ref.mounted) return;
      state = AsyncData(fresh);
      _syncOngoingTimer(fresh);
    } catch (e, st) {
      if (!ref.mounted) return;
      if (fallbackState != null) {
        state = AsyncData(fallbackState);
      } else {
        state = AsyncError(e, st);
        _ongoingTimer.cancel();
      }
    }
  }

  /// Updates the status filter and reloads page 1.
  Future<void> setStatusFilter(TripStatus? status) => _runFirstPageLoad(
    _currentVehicleId,
    statusFilter: status,
    dateRange: state.asData?.value.dateRange,
  );

  /// Updates the date range filter and reloads page 1.
  Future<void> setDateRange(TripDateRange? range) => _runFirstPageLoad(
    _currentVehicleId,
    statusFilter: state.asData?.value.statusFilter,
    dateRange: range,
  );

  /// Clears all active filters and reloads page 1.
  Future<void> clearFilters() => _runFirstPageLoad(_currentVehicleId);

  /// Appends the next page of trips. De-duplicates by tripId and prevents duplicate requests.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    final vehicleId = _currentVehicleId;
    if (current == null ||
        vehicleId == null ||
        vehicleId.isEmpty ||
        !current.hasMore ||
        current.isLoadingMore ||
        _isFetchingPage) {
      return;
    }

    _isFetchingPage = true;
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    final nextPage = current.page + 1;
    try {
      final paged = await fetchTripsPage(
        repository: _repository!,
        vehicleId: vehicleId,
        page: nextPage,
        statusFilter: current.statusFilter,
        dateRange: current.dateRange,
      );
      if (!ref.mounted) return;
      final updated = mergeNextTripsPage(current, paged, nextPage);
      state = AsyncData(updated);
      _syncOngoingTimer(updated);
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(current.copyWith(isLoadingMore: false, error: e));
    } finally {
      _isFetchingPage = false;
    }
  }

  void _syncOngoingTimer(TripsState tripsState) => _ongoingTimer.sync(
    isScreenVisible: _isScreenVisible,
    tripsState: tripsState,
    onTick: refresh,
  );
}

/// Provider for paginated trips list.
final tripsProvider = AsyncNotifierProvider<TripsNotifier, TripsState>(
  TripsNotifier.new,
);
