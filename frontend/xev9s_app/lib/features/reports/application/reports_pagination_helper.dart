import '../../../core/constants/app_constants.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';
import 'reports_state.dart';

Future<ReportsState?> fetchReportsFirstPage({
  required ReportRepository repository,
  required String vehicleId,
  required bool Function() isSameVehicle,
  ReportStatus? statusFilter,
}) async {
  final result = await repository.listReports(
    vehicleId: vehicleId,
    status: statusFilter,
    page: 1,
    pageSize: AppConstants.reportsPageSize,
  );
  if (!isSameVehicle()) return null;
  return ReportsState(
    items: result.items,
    page: 1,
    hasMore: computeReportsHasMore(result),
    statusFilter: statusFilter,
  );
}

Future<ReportsState?> refreshReportsFirstPage({
  required ReportRepository repository,
  required String vehicleId,
  required ReportsState current,
  required bool Function() isSameVehicle,
}) async {
  final result = await repository.listReports(
    vehicleId: vehicleId,
    status: current.statusFilter,
    page: 1,
    pageSize: AppConstants.reportsPageSize,
  );
  if (!isSameVehicle()) return null;
  return current.copyWith(
    items: result.items,
    page: 1,
    hasMore: computeReportsHasMore(result),
    isLoadingMore: false,
    clearError: true,
    pollingTimedOut: false,
  );
}

Future<ReportsState?> fetchReportsNextPage({
  required ReportRepository repository,
  required String vehicleId,
  required ReportsState current,
  required bool Function() isSameVehicle,
}) async {
  final nextPage = current.page + 1;
  final result = await repository.listReports(
    vehicleId: vehicleId,
    status: current.statusFilter,
    page: nextPage,
    pageSize: AppConstants.reportsPageSize,
  );
  if (!isSameVehicle()) return null;
  return current.copyWith(
    items: mergeReportPages(current.items, result.items),
    page: nextPage,
    hasMore: computeReportsHasMore(result),
    isLoadingMore: false,
    clearError: true,
  );
}

Future<ReportsState?> fetchSingleUpdatedReportState({
  required ReportRepository repository,
  required String reportId,
  required ReportsState? Function() getLatestState,
}) async {
  try {
    final updated = await repository.getReport(reportId);
    final latest = getLatestState();
    if (latest == null) return null;
    final applied = applyReportUpdates(latest.items, [updated]);
    return latest.copyWith(
      items: applied.items,
      recentlyCompletedReport: applied.newlyCompleted,
    );
  } catch (_) {
    return null;
  }
}
