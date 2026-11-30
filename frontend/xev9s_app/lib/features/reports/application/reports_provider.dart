import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/files/file_saver_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/report_repository.dart';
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
      statusFilter:
          clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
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

/// Manages paginated reports, visibility-aware polling with back-off, and
/// logout/vehicle-change cleanup.
class ReportsNotifier extends AsyncNotifier<ReportsState> {
  ReportRepository? _repository;
  String? _currentVehicleId;
  bool _isAuthenticated = false;
  bool _isFetchingPage = false;
  bool _isScreenVisible = false;
  Timer? _pollTimer;
  int _currentPollIntervalSeconds = AppConstants.reportPollIntervalSeconds;
  DateTime? _pollStartedAt;
  final DateTime Function() _clock;

  ReportsNotifier({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  @override
  FutureOr<ReportsState> build() async {
    _repository = ref.watch(reportRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final authState = ref.watch(authControllerProvider);

    _currentVehicleId = vehicleId;
    _isAuthenticated = authState is AuthAuthenticated;
    _stopPolling();

    ref.onDispose(_stopPolling);

    if (!_isAuthenticated || vehicleId == null || vehicleId.isEmpty) {
      return const ReportsState(items: [], page: 1, hasMore: false);
    }

    final result = await _repository!.listReports(
      vehicleId: vehicleId,
      page: 1,
      pageSize: AppConstants.reportsPageSize,
    );
    final hasMore = result.pagination != null
        ? result.pagination!.page < result.pagination!.totalPages
        : result.items.length >= AppConstants.reportsPageSize;

    final initialState = ReportsState(
      items: result.items,
      page: 1,
      hasMore: hasMore,
    );
    _schedulePollingIfNeeded(initialState);
    return initialState;
  }

  /// Controls whether background status polling is active.
  /// Polling runs only when the reports screen or request sheet is visible.
  void setScreenVisible(bool visible) {
    _isScreenVisible = visible;
    if (!visible) {
      _stopPolling();
    } else {
      final current = state.asData?.value;
      if (current != null) {
        _schedulePollingIfNeeded(current);
      }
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
    final vehicleId = _currentVehicleId;
    final repository = _repository;
    if (!_isAuthenticated ||
        vehicleId == null ||
        vehicleId.isEmpty ||
        repository == null) {
      return;
    }

    _isFetchingPage = true;
    state = const AsyncLoading();
    try {
      final result = await repository.listReports(
        vehicleId: vehicleId,
        status: statusFilter,
        page: 1,
        pageSize: AppConstants.reportsPageSize,
      );
      if (vehicleId != _currentVehicleId) return;
      final hasMore = result.pagination != null
          ? result.pagination!.page < result.pagination!.totalPages
          : result.items.length >= AppConstants.reportsPageSize;
      final nextState = ReportsState(
        items: result.items,
        page: 1,
        hasMore: hasMore,
        statusFilter: statusFilter,
      );
      state = AsyncData(nextState);
      _resetPollingBackoff();
      _schedulePollingIfNeeded(nextState);
    } catch (error, stackTrace) {
      if (vehicleId != _currentVehicleId) return;
      state = AsyncError(error, stackTrace);
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Refreshes page 1 while keeping existing items visible.
  Future<void> refresh() async {
    final vehicleId = _currentVehicleId;
    final repository = _repository;
    if (!_isAuthenticated ||
        vehicleId == null ||
        vehicleId.isEmpty ||
        repository == null) {
      return;
    }

    final current = state.asData?.value;
    if (current == null) {
      await loadFirstPage();
      return;
    }

    _isFetchingPage = true;
    try {
      final result = await repository.listReports(
        vehicleId: vehicleId,
        status: current.statusFilter,
        page: 1,
        pageSize: AppConstants.reportsPageSize,
      );
      if (vehicleId != _currentVehicleId) return;
      final hasMore = result.pagination != null
          ? result.pagination!.page < result.pagination!.totalPages
          : result.items.length >= AppConstants.reportsPageSize;
      final nextState = current.copyWith(
        items: result.items,
        page: 1,
        hasMore: hasMore,
        isLoadingMore: false,
        clearError: true,
        pollingTimedOut: false,
      );
      state = AsyncData(nextState);
      _resetPollingBackoff();
      _schedulePollingIfNeeded(nextState);
    } catch (error) {
      if (vehicleId != _currentVehicleId) return;
      state = AsyncData(current.copyWith(error: error, isLoadingMore: false));
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Appends the next page of reports for infinite scroll.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    final vehicleId = _currentVehicleId;
    final repository = _repository;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        _isFetchingPage ||
        !_isAuthenticated ||
        vehicleId == null ||
        vehicleId.isEmpty ||
        repository == null) {
      return;
    }

    _isFetchingPage = true;
    state = AsyncData(current.copyWith(isLoadingMore: true, clearError: true));
    try {
      final nextPage = current.page + 1;
      final result = await repository.listReports(
        vehicleId: vehicleId,
        status: current.statusFilter,
        page: nextPage,
        pageSize: AppConstants.reportsPageSize,
      );
      if (vehicleId != _currentVehicleId) return;

      final existingIds = current.items.map((e) => e.reportId).toSet();
      final merged = [
        ...current.items,
        ...result.items.where((r) => !existingIds.contains(r.reportId)),
      ];
      final hasMore = result.pagination != null
          ? result.pagination!.page < result.pagination!.totalPages
          : result.items.length >= AppConstants.reportsPageSize;

      final nextState = current.copyWith(
        items: merged,
        page: nextPage,
        hasMore: hasMore,
        isLoadingMore: false,
        clearError: true,
      );
      state = AsyncData(nextState);
      _schedulePollingIfNeeded(nextState);
    } catch (error) {
      if (vehicleId != _currentVehicleId) return;
      state = AsyncData(current.copyWith(isLoadingMore: false, error: error));
    } finally {
      _isFetchingPage = false;
    }
  }

  /// Inserts a newly requested report at the top of the list and starts tracking.
  void addRequestedReport(Report report) {
    final current = state.asData?.value ?? const ReportsState();
    final filtered = current.items
        .where((item) => item.reportId != report.reportId)
        .toList();
    final nextState = current.copyWith(
      items: [report, ...filtered],
      pollingTimedOut: false,
      clearError: true,
    );
    state = AsyncData(nextState);
    _resetPollingBackoff();
    _schedulePollingIfNeeded(nextState);
  }

  /// Refreshes a single report by [reportId] (e.g. after 409 REPORT_NOT_READY).
  Future<void> refreshReport(String reportId) async {
    final repository = _repository;
    final current = state.asData?.value;
    if (repository == null || current == null || !_isAuthenticated) return;
    try {
      final updated = await repository.getReport(reportId);
      _applyUpdatedReports([updated]);
    } catch (_) {
      // Leave current state intact if single refresh fails.
    }
  }

  void _resetPollingBackoff() {
    _currentPollIntervalSeconds = AppConstants.reportPollIntervalSeconds;
    _pollStartedAt = null;
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _schedulePollingIfNeeded(ReportsState current) {
    _stopPolling();
    if (!_isAuthenticated ||
        !_isScreenVisible ||
        !current.hasPendingReports ||
        current.pollingTimedOut) {
      return;
    }

    _pollStartedAt ??= _clock();
    final elapsedSeconds = _clock().difference(_pollStartedAt!).inSeconds;
    if (elapsedSeconds >= AppConstants.reportPollMaxTotalSeconds) {
      state = AsyncData(current.copyWith(pollingTimedOut: true));
      return;
    }

    _pollTimer = Timer(
      Duration(seconds: _currentPollIntervalSeconds),
      _pollPendingReports,
    );
  }

  Future<void> _pollPendingReports() async {
    final current = state.asData?.value;
    final repository = _repository;
    if (current == null ||
        repository == null ||
        !_isAuthenticated ||
        !_isScreenVisible) {
      return;
    }

    _pollStartedAt ??= _clock();
    final elapsedSeconds = _clock().difference(_pollStartedAt!).inSeconds;
    if (elapsedSeconds >= AppConstants.reportPollMaxTotalSeconds) {
      state = AsyncData(current.copyWith(pollingTimedOut: true));
      return;
    }

    final pending = current.items.where((r) => !r.status.isFinal).toList();
    if (pending.isEmpty) {
      _resetPollingBackoff();
      return;
    }

    final updates = <Report>[];
    for (final item in pending) {
      try {
        final updated = await repository.getReport(item.reportId);
        updates.add(updated);
      } catch (_) {
        // Keep polling on transient errors until total cap.
      }
    }

    if (!_isAuthenticated || !_isScreenVisible) return;

    if (updates.isNotEmpty) {
      _applyUpdatedReports(updates);
    }

    // Gentle back-off up to reportPollMaxIntervalSeconds.
    _currentPollIntervalSeconds = (_currentPollIntervalSeconds + 2).clamp(
      AppConstants.reportPollIntervalSeconds,
      AppConstants.reportPollMaxIntervalSeconds,
    );

    final latest = state.asData?.value;
    if (latest != null) {
      if (!latest.hasPendingReports) {
        _resetPollingBackoff();
      } else {
        _schedulePollingIfNeeded(latest);
      }
    }
  }

  void _applyUpdatedReports(List<Report> updates) {
    final current = state.asData?.value;
    if (current == null) return;
    final byId = {for (final r in updates) r.reportId: r};
    Report? newlyCompleted;

    final nextItems = current.items.map((existing) {
      final updated = byId[existing.reportId];
      if (updated == null) return existing;
      if (existing.status != ReportStatus.completed &&
          updated.status == ReportStatus.completed) {
        newlyCompleted = updated;
      }
      return updated;
    }).toList();

    state = AsyncData(
      current.copyWith(
        items: nextItems,
        recentlyCompletedReport: newlyCompleted,
      ),
    );
  }
}

final reportsProvider = AsyncNotifierProvider<ReportsNotifier, ReportsState>(
  ReportsNotifier.new,
);

/// State for [ReportRequestController].
class ReportRequestState extends Equatable {
  const ReportRequestState({
    this.isSubmitting = false,
    this.error,
    this.lastSubmitted,
  });

  final bool isSubmitting;
  final Object? error;
  final Report? lastSubmitted;

  @override
  List<Object?> get props => [isSubmitting, error, lastSubmitted];
}

/// Handles report creation requests and prevents double submissions.
class ReportRequestController extends Notifier<ReportRequestState> {
  @override
  ReportRequestState build() {
    ref.watch(authControllerProvider);
    ref.watch(selectedVehicleProvider);
    return const ReportRequestState();
  }

  Future<Report?> submit(CreateReportInput input) async {
    if (state.isSubmitting) return null;
    state = const ReportRequestState(isSubmitting: true);
    try {
      final repo = ref.read(reportRepositoryProvider);
      final created = await repo.requestReport(input);
      ref.read(reportsProvider.notifier).addRequestedReport(created);
      state = ReportRequestState(isSubmitting: false, lastSubmitted: created);
      return created;
    } catch (error) {
      state = ReportRequestState(isSubmitting: false, error: error);
      return null;
    }
  }

  /// Retrying a failed report always creates a NEW report request.
  Future<Report?> retryFailedReport(Report failedReport) {
    return submit(
      CreateReportInput(
        vehicleId: failedReport.vehicleId,
        reportType: failedReport.reportType,
        format: failedReport.format,
        from: failedReport.from,
        to: failedReport.to,
      ),
    );
  }

  void clearError() {
    if (state.error != null) {
      state = ReportRequestState(
        isSubmitting: state.isSubmitting,
        lastSubmitted: state.lastSubmitted,
      );
    }
  }
}

final reportRequestControllerProvider =
    NotifierProvider<ReportRequestController, ReportRequestState>(
  ReportRequestController.new,
);

/// Per-report download lifecycle status.
enum ReportDownloadPhase { idle, downloading, saved, failed }

/// State for a single report download.
class ReportDownloadState extends Equatable {
  const ReportDownloadState({
    this.phase = ReportDownloadPhase.idle,
    this.fileName,
    this.savedLocation,
    this.errorMessage,
  });

  const ReportDownloadState.idle() : this(phase: ReportDownloadPhase.idle);

  final ReportDownloadPhase phase;
  final String? fileName;
  final String? savedLocation;
  final String? errorMessage;

  bool get isDownloading => phase == ReportDownloadPhase.downloading;

  @override
  List<Object?> get props => [phase, fileName, savedLocation, errorMessage];
}

/// Manages per-report binary downloads and delegates saving to [FileSaverService].
class ReportDownloadController extends Notifier<Map<String, ReportDownloadState>> {
  @override
  Map<String, ReportDownloadState> build() {
    ref.watch(authControllerProvider);
    ref.watch(selectedVehicleProvider);
    return const {};
  }

  ReportDownloadState stateFor(String reportId) =>
      state[reportId] ?? const ReportDownloadState.idle();

  Future<void> download(String reportId, {Report? reportHint}) async {
    if (stateFor(reportId).isDownloading) return;

    _setReportState(
      reportId,
      const ReportDownloadState(phase: ReportDownloadPhase.downloading),
    );

    try {
      final repo = ref.read(reportRepositoryProvider);
      final saver = ref.read(fileSaverServiceProvider);
      final downloaded = await repo.download(reportId, reportHint: reportHint);
      final savedLocation = await saver.save(
        bytes: downloaded.bytes,
        fileName: downloaded.fileName,
        mimeType: downloaded.mimeType,
      );

      _setReportState(
        reportId,
        ReportDownloadState(
          phase: ReportDownloadPhase.saved,
          fileName: downloaded.fileName,
          savedLocation: savedLocation.isNotEmpty ? savedLocation : null,
        ),
      );
    } on AppError catch (error) {
      if (error.code == ApiErrorCode.reportNotReady || error.httpStatus == 409) {
        await ref.read(reportsProvider.notifier).refreshReport(reportId);
        _setReportState(
          reportId,
          const ReportDownloadState(
            phase: ReportDownloadPhase.failed,
            errorMessage: "This report isn't ready yet.",
          ),
        );
        return;
      }
      _setReportState(
        reportId,
        ReportDownloadState(
          phase: ReportDownloadPhase.failed,
          errorMessage: error.displayMessage,
        ),
      );
    } catch (error) {
      _setReportState(
        reportId,
        const ReportDownloadState(
          phase: ReportDownloadPhase.failed,
          errorMessage: 'Failed to download report. Please try again.',
        ),
      );
    }
  }

  void _setReportState(String reportId, ReportDownloadState next) {
    state = {
      ...state,
      reportId: next,
    };
  }
}

final reportDownloadControllerProvider =
    NotifierProvider<ReportDownloadController, Map<String, ReportDownloadState>>(
  ReportDownloadController.new,
);
