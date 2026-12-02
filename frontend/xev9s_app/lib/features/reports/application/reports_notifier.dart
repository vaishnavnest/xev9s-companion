import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';
import 'reports_pagination_helper.dart';
import 'reports_polling_helper.dart';
import 'reports_state.dart';

/// Manages paginated reports, visibility-aware polling with back-off, and
/// logout/vehicle-change cleanup.
class ReportsNotifier extends AsyncNotifier<ReportsState> {
  ReportsNotifier({DateTime Function()? clock})
    : _polling = ReportsPollingHelper(clock: clock);

  final ReportsPollingHelper _polling;
  ReportRepository? _repository;
  String? _currentVehicleId;
  bool _isAuthenticated = false;
  bool _isFetchingPage = false;
  bool _isScreenVisible = false;

  bool get _canFetch =>
      _isAuthenticated &&
      _currentVehicleId != null &&
      _currentVehicleId!.isNotEmpty &&
      _repository != null;

  @override
  FutureOr<ReportsState> build() async {
    _repository = ref.watch(reportRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final authState = ref.watch(authControllerProvider);

    _currentVehicleId = vehicleId;
    _isAuthenticated = authState is AuthAuthenticated;
    _polling.stop();
    ref.onDispose(_polling.stop);

    if (!_canFetch) {
      return const ReportsState(items: [], page: 1, hasMore: false);
    }

    final initialState = await fetchReportsFirstPage(
      repository: _repository!,
      vehicleId: vehicleId!,
      isSameVehicle: () => vehicleId == _currentVehicleId,
    );
    final resolved =
        initialState ?? const ReportsState(items: [], hasMore: false);
    _schedulePolling(resolved);
    return resolved;
  }

  /// Controls whether background status polling is active.
  void setScreenVisible(bool visible) {
    _isScreenVisible = visible;
    if (!visible) {
      _polling.stop();
    } else {
      final current = state.asData?.value;
      if (current != null) _schedulePolling(current);
    }
  }

  /// Clears the last completion banner/snackbar trigger once consumed.
  void clearRecentlyCompletedReport() {
    final current = state.asData?.value;
    if (current != null && current.recentlyCompletedReport != null) {
      state = AsyncData(current.copyWith(clearRecentlyCompletedReport: true));
    }
  }

  /// Reloads page 1 from scratch.
  Future<void> loadFirstPage({ReportStatus? statusFilter}) async {
    if (!_canFetch) return;
    final vehicleId = _currentVehicleId!;
    _isFetchingPage = true;
    state = const AsyncLoading();
    try {
      final nextState = await fetchReportsFirstPage(
        repository: _repository!,
        vehicleId: vehicleId,
        statusFilter: statusFilter,
        isSameVehicle: () => vehicleId == _currentVehicleId,
      );
      if (nextState == null) return;
      state = AsyncData(nextState);
      _polling.resetBackoff();
      _schedulePolling(nextState);
    } catch (error, stackTrace) {
      if (vehicleId == _currentVehicleId) state = AsyncError(error, stackTrace);
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Refreshes page 1 while keeping existing items visible.
  Future<void> refresh() async {
    if (!_canFetch) return;
    final current = state.asData?.value;
    if (current == null) {
      await loadFirstPage();
      return;
    }
    final vehicleId = _currentVehicleId!;
    _isFetchingPage = true;
    try {
      final nextState = await refreshReportsFirstPage(
        repository: _repository!,
        vehicleId: vehicleId,
        current: current,
        isSameVehicle: () => vehicleId == _currentVehicleId,
      );
      if (nextState == null) return;
      state = AsyncData(nextState);
      _polling.resetBackoff();
      _schedulePolling(nextState);
    } catch (error) {
      if (vehicleId == _currentVehicleId) {
        state = AsyncData(current.copyWith(error: error, isLoadingMore: false));
      }
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Appends the next page of reports for infinite scroll.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        _isFetchingPage ||
        !_canFetch) {
      return;
    }
    final vehicleId = _currentVehicleId!;
    _isFetchingPage = true;
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      final nextState = await fetchReportsNextPage(
        repository: _repository!,
        vehicleId: vehicleId,
        current: current,
        isSameVehicle: () => vehicleId == _currentVehicleId,
      );
      if (nextState == null) return;
      state = AsyncData(nextState);
      _schedulePolling(nextState);
    } catch (error) {
      if (vehicleId == _currentVehicleId) {
        state = AsyncData(current.copyWith(isLoadingMore: false, error: error));
      }
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Inserts a newly requested report at the top of the list and starts tracking.
  void addRequestedReport(Report report) {
    final nextState = insertRequestedReport(
      state.asData?.value ?? const ReportsState(),
      report,
    );
    state = AsyncData(nextState);
    _polling.resetBackoff();
    _schedulePolling(nextState);
  }

  /// Refreshes a single report by [reportId] (e.g. after 409 REPORT_NOT_READY).
  Future<void> refreshReport(String reportId) async {
    if (!_isAuthenticated || _repository == null) return;
    if (state.asData?.value == null) return;
    final nextState = await fetchSingleUpdatedReportState(
      repository: _repository!,
      reportId: reportId,
      getLatestState: () => state.asData?.value,
    );
    if (nextState != null) state = AsyncData(nextState);
  }

  void _schedulePolling(ReportsState current) => _polling.scheduleIfNeeded(
    current: current,
    isAuthenticated: () => _isAuthenticated,
    isScreenVisible: () => _isScreenVisible,
    getRepository: () => _repository,
    getLatestState: () => state.asData?.value,
    setState: (next) => state = AsyncData(next),
  );
}

final reportsProvider = AsyncNotifierProvider<ReportsNotifier, ReportsState>(
  ReportsNotifier.new,
);
