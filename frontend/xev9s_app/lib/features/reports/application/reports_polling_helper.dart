import 'dart:async';

import '../../../core/constants/app_constants.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';
import 'reports_state.dart';

/// Handles visibility-aware background polling with backoff for pending reports.
class ReportsPollingHelper {
  ReportsPollingHelper({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  Timer? _pollTimer;
  int _currentPollIntervalSeconds = AppConstants.reportPollIntervalSeconds;
  DateTime? _pollStartedAt;

  void resetBackoff() {
    _currentPollIntervalSeconds = AppConstants.reportPollIntervalSeconds;
    _pollStartedAt = null;
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void scheduleIfNeeded({
    required ReportsState current,
    required bool Function() isAuthenticated,
    required bool Function() isScreenVisible,
    required ReportRepository? Function() getRepository,
    required ReportsState? Function() getLatestState,
    required void Function(ReportsState next) setState,
  }) {
    stop();
    if (!isAuthenticated() ||
        !isScreenVisible() ||
        !current.hasPendingReports ||
        current.pollingTimedOut) {
      return;
    }

    _pollStartedAt ??= _clock();
    final elapsedSeconds = _clock().difference(_pollStartedAt!).inSeconds;
    if (elapsedSeconds >= AppConstants.reportPollMaxTotalSeconds) {
      setState(current.copyWith(pollingTimedOut: true));
      return;
    }

    _pollTimer = Timer(
      Duration(seconds: _currentPollIntervalSeconds),
      () => _pollPending(
        isAuthenticated: isAuthenticated,
        isScreenVisible: isScreenVisible,
        getRepository: getRepository,
        getLatestState: getLatestState,
        setState: setState,
      ),
    );
  }

  Future<void> _pollPending({
    required bool Function() isAuthenticated,
    required bool Function() isScreenVisible,
    required ReportRepository? Function() getRepository,
    required ReportsState? Function() getLatestState,
    required void Function(ReportsState next) setState,
  }) async {
    final current = getLatestState();
    final repository = getRepository();
    if (current == null ||
        repository == null ||
        !isAuthenticated() ||
        !isScreenVisible()) {
      return;
    }

    _pollStartedAt ??= _clock();
    final elapsedSeconds = _clock().difference(_pollStartedAt!).inSeconds;
    if (elapsedSeconds >= AppConstants.reportPollMaxTotalSeconds) {
      setState(current.copyWith(pollingTimedOut: true));
      return;
    }

    final pending = current.items.where((r) => !r.status.isFinal).toList();
    if (pending.isEmpty) {
      resetBackoff();
      return;
    }

    final updates = <Report>[];
    for (final item in pending) {
      try {
        updates.add(await repository.getReport(item.reportId));
      } catch (_) {}
    }

    if (!isAuthenticated() || !isScreenVisible()) return;

    if (updates.isNotEmpty) {
      final latestBefore = getLatestState();
      if (latestBefore != null) {
        final applied = applyReportUpdates(latestBefore.items, updates);
        setState(
          latestBefore.copyWith(
            items: applied.items,
            recentlyCompletedReport: applied.newlyCompleted,
          ),
        );
      }
    }

    _currentPollIntervalSeconds = (_currentPollIntervalSeconds + 2).clamp(
      AppConstants.reportPollIntervalSeconds,
      AppConstants.reportPollMaxIntervalSeconds,
    );

    final latest = getLatestState();
    if (latest != null) {
      if (!latest.hasPendingReports) {
        resetBackoff();
      } else {
        scheduleIfNeeded(
          current: latest,
          isAuthenticated: isAuthenticated,
          isScreenVisible: isScreenVisible,
          getRepository: getRepository,
          getLatestState: getLatestState,
          setState: setState,
        );
      }
    }
  }
}
