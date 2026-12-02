import 'package:equatable/equatable.dart';

import '../../../vehicles/domain/vehicle_status.dart';
import '../../domain/charging_session.dart';

/// State of the paginated charging sessions list.
class ChargingSessionsState extends Equatable {
  const ChargingSessionsState({
    this.items = const <ChargingSession>[],
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.statusFilter,
    this.loadMoreError,
  });

  final List<ChargingSession> items;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final ChargingState? statusFilter;
  final Object? loadMoreError;

  ChargingSessionsState copyWith({
    List<ChargingSession>? items,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    ChargingState? statusFilter,
    bool clearStatusFilter = false,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return ChargingSessionsState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      statusFilter: clearStatusFilter
          ? null
          : (statusFilter ?? this.statusFilter),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }

  @override
  List<Object?> get props => [
    items,
    page,
    hasMore,
    isLoadingMore,
    statusFilter,
    loadMoreError,
  ];
}
