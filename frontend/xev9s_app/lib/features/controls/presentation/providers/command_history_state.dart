import 'package:equatable/equatable.dart';

import '../../domain/command.dart';
import '../../domain/command_status.dart';
import '../../domain/command_type.dart';

/// State representation for paginated command history (UC-05).
class CommandHistoryState extends Equatable {
  const CommandHistoryState({
    this.items = const [],
    this.page = 1,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreError,
    this.statusFilter,
    this.typeFilter,
  });

  final List<Command> items;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final Object? loadMoreError;
  final CommandStatus? statusFilter;
  final CommandType? typeFilter;

  CommandHistoryState copyWith({
    List<Command>? items,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
    CommandStatus? statusFilter,
    bool clearStatusFilter = false,
    CommandType? typeFilter,
    bool clearTypeFilter = false,
  }) {
    return CommandHistoryState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
      statusFilter: clearStatusFilter
          ? null
          : (statusFilter ?? this.statusFilter),
      typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
    );
  }

  @override
  List<Object?> get props => [
    items,
    page,
    hasMore,
    isLoadingMore,
    loadMoreError,
    statusFilter,
    typeFilter,
  ];
}
