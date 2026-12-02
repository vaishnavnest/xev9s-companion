import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_response.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../vehicles/application/vehicle_status_provider.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/domain/vehicle_status.dart';
import '../data/trip_repository.dart';
import '../domain/route_utils.dart';
import '../domain/trip.dart';
import '../domain/trip_status.dart';
import 'trips_state.dart';

/// Registers Riverpod listeners for vehicle driving transitions, realtime
/// resync signals, and `trip.completed` events.
void registerTripsListeners(
  Ref ref, {
  required String? Function() getCurrentVehicleId,
  required VoidCallback onRefresh,
}) {
  ref.listen<AsyncValue<VehicleStatus?>>(vehicleStatusProvider, (prev, next) {
    final prevState = prev?.asData?.value?.vehicleState;
    final nextState = next.asData?.value?.vehicleState;
    if (prevState == VehicleState.driving &&
        nextState != null &&
        nextState != VehicleState.driving) {
      onRefresh();
    }
  });

  ref.listen<AsyncValue<void>>(realtimeResyncProvider, (_, next) {
    next.whenData((_) => onRefresh());
  });

  ref.listen<AsyncValue<RealtimeEvent>>(realtimeEventsProvider, (_, next) {
    next.whenData((event) {
      if (event.type == RealtimeEventType.tripCompleted &&
          event.vehicleId == getCurrentVehicleId()) {
        onRefresh();
      }
    });
  });
}

/// Manages periodic auto-refresh while the trips screen is visible and an
/// ongoing trip is active.
class TripsOngoingRefreshTimer {
  Timer? _timer;

  void sync({
    required bool isScreenVisible,
    required TripsState tripsState,
    required VoidCallback onTick,
  }) {
    if (isScreenVisible && tripsState.hasOngoingTrip) {
      _timer ??= Timer.periodic(
        const Duration(seconds: AppConstants.ongoingTripRefreshSeconds),
        (_) => onTick(),
      );
    } else {
      cancel();
    }
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Fetches a single trips page from [repository] using the active filters.
Future<PagedResult<Trip>> fetchTripsPage({
  required TripRepository repository,
  required String vehicleId,
  required int page,
  TripStatus? statusFilter,
  TripDateRange? dateRange,
}) {
  String? fromIso;
  String? toIso;
  if (dateRange != null) {
    final (from, to) = dateRangeToQuery(dateRange);
    fromIso = from;
    toIso = to;
  }

  return repository.listTrips(
    vehicleId,
    page: page,
    pageSize: AppConstants.tripsPageSize,
    sort: '-started_at',
    status: statusFilter,
    from: fromIso,
    to: toIso,
  );
}

/// Builds a fresh page-1 [TripsState] from [paged].
TripsState buildFirstTripsPageState(
  PagedResult<Trip> paged, {
  TripStatus? statusFilter,
  TripDateRange? dateRange,
}) {
  final totalPages = paged.pagination?.totalPages ?? 1;
  final hasMore = 1 < totalPages && paged.items.isNotEmpty;

  return TripsState(
    items: paged.items,
    page: 1,
    hasMore: hasMore,
    statusFilter: statusFilter,
    dateRange: dateRange,
  );
}

/// Appends [paged] items for [nextPage] onto [current], deduplicating by
/// `tripId`.
TripsState mergeNextTripsPage(
  TripsState current,
  PagedResult<Trip> paged,
  int nextPage,
) {
  final existingIds = current.items.map((e) => e.tripId).toSet();
  final newUnique = paged.items
      .where((e) => !existingIds.contains(e.tripId))
      .toList();

  final combined = List<Trip>.from(current.items)..addAll(newUnique);
  final totalPages = paged.pagination?.totalPages ?? nextPage;
  final hasMore = nextPage < totalPages && paged.items.isNotEmpty;

  return current.copyWith(
    items: combined,
    page: nextPage,
    hasMore: hasMore,
    isLoadingMore: false,
    clearError: true,
  );
}
