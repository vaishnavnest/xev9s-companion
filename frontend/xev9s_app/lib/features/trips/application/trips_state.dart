import 'package:equatable/equatable.dart';

import '../domain/route_utils.dart';
import '../domain/trip.dart';
import '../domain/trip_status.dart';

/// State of the paginated trips history list (UC-06).
class TripsState extends Equatable {
  const TripsState({
    this.items = const <Trip>[],
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.statusFilter,
    this.dateRange,
    this.error,
  });

  final List<Trip> items;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final TripStatus? statusFilter;
  final TripDateRange? dateRange;
  final Object? error;

  bool get hasActiveFilters => statusFilter != null || dateRange != null;
  bool get hasOngoingTrip => items.any((t) => t.isOngoing);

  TripsState copyWith({
    List<Trip>? items,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    TripStatus? statusFilter,
    bool clearStatusFilter = false,
    TripDateRange? dateRange,
    bool clearDateRange = false,
    Object? error,
    bool clearError = false,
  }) {
    return TripsState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      statusFilter: clearStatusFilter
          ? null
          : (statusFilter ?? this.statusFilter),
      dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [
    items,
    page,
    hasMore,
    isLoadingMore,
    statusFilter,
    dateRange,
    error,
  ];
}
