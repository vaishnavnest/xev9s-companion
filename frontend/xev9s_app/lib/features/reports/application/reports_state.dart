import 'package:equatable/equatable.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_response.dart';
import '../domain/report.dart';

/// State of the paginated reports list and its active polling lifecycle.
class ReportsState extends Equatable {
  const ReportsState({
    this.items = const <Report>[],
    this.page = 1,
    this.hasMore = true,
    this.isLoadingMore = false,
    this.statusFilter,
    this.error,
    this.pollingTimedOut = false,
    this.recentlyCompletedReport,
  });

  final List<Report> items;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final ReportStatus? statusFilter;
  final Object? error;
  final bool pollingTimedOut;
  final Report? recentlyCompletedReport;

  bool get hasPendingReports => items.any((r) => !r.status.isFinal);

  ReportsState copyWith({
    List<Report>? items,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    ReportStatus? statusFilter,
    bool clearStatusFilter = false,
    Object? error,
    bool clearError = false,
    bool? pollingTimedOut,
    Report? recentlyCompletedReport,
    bool clearRecentlyCompletedReport = false,
  }) {
    return ReportsState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      statusFilter: clearStatusFilter
          ? null
          : (statusFilter ?? this.statusFilter),
      error: clearError ? null : (error ?? this.error),
      pollingTimedOut: pollingTimedOut ?? this.pollingTimedOut,
      recentlyCompletedReport: clearRecentlyCompletedReport
          ? null
          : (recentlyCompletedReport ?? this.recentlyCompletedReport),
    );
  }

  @override
  List<Object?> get props => [
    items,
    page,
    hasMore,
    isLoadingMore,
    statusFilter,
    error,
    pollingTimedOut,
    recentlyCompletedReport,
  ];
}

bool computeReportsHasMore(PagedResult<Report> result) {
  if (result.pagination != null) {
    return result.pagination!.page < result.pagination!.totalPages;
  }
  return result.items.length >= AppConstants.reportsPageSize;
}

List<Report> mergeReportPages(List<Report> existing, List<Report> incoming) {
  final existingIds = existing.map((e) => e.reportId).toSet();
  return [
    ...existing,
    ...incoming.where((r) => !existingIds.contains(r.reportId)),
  ];
}

({List<Report> items, Report? newlyCompleted}) applyReportUpdates(
  List<Report> currentItems,
  List<Report> updates,
) {
  final byId = {for (final r in updates) r.reportId: r};
  Report? newlyCompleted;
  final nextItems = currentItems.map((existing) {
    final updated = byId[existing.reportId];
    if (updated == null) return existing;
    if (existing.status != ReportStatus.completed &&
        updated.status == ReportStatus.completed) {
      newlyCompleted = updated;
    }
    return updated;
  }).toList();
  return (items: nextItems, newlyCompleted: newlyCompleted);
}

ReportsState insertRequestedReport(ReportsState current, Report report) {
  final filtered = current.items
      .where((item) => item.reportId != report.reportId)
      .toList();
  return current.copyWith(
    items: [report, ...filtered],
    pollingTimedOut: false,
    clearError: true,
  );
}
