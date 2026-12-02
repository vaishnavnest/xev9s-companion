import 'dart:async';

/// Manages per-vehicle tracking, auto-dismiss, and post-success refresh timers
/// along with poll/event timestamps for [CommandTrackerNotifier].
class CommandTrackerTimers {
  final Map<String, Timer> _trackingTimers = {};
  final Map<String, Timer> _autoDismissTimers = {};
  final Map<String, Timer> _postSuccessRefreshTimers = {};
  final Map<String, DateTime> _lastEventTimes = {};
  final Map<String, DateTime> _lastPollTimes = {};
  final Map<String, bool> _isPolling = {};

  void disposeAll() {
    for (final timer in _trackingTimers.values) {
      timer.cancel();
    }
    _trackingTimers.clear();
    for (final timer in _autoDismissTimers.values) {
      timer.cancel();
    }
    _autoDismissTimers.clear();
    for (final timer in _postSuccessRefreshTimers.values) {
      timer.cancel();
    }
    _postSuccessRefreshTimers.clear();
    _lastEventTimes.clear();
    _lastPollTimes.clear();
    _isPolling.clear();
  }

  void disposeVehicle(String vehicleId) {
    _trackingTimers.remove(vehicleId)?.cancel();
    _autoDismissTimers.remove(vehicleId)?.cancel();
    _postSuccessRefreshTimers.remove(vehicleId)?.cancel();
    _lastEventTimes.remove(vehicleId);
    _lastPollTimes.remove(vehicleId);
    _isPolling.remove(vehicleId);
  }

  void startTracking(String vehicleId, void Function() onTick) {
    disposeVehicle(vehicleId);
    final now = DateTime.now();
    _lastEventTimes[vehicleId] = now;
    _lastPollTimes[vehicleId] = now;
    _isPolling[vehicleId] = false;
    _trackingTimers[vehicleId] = Timer.periodic(
      const Duration(seconds: 1),
      (_) => onTick(),
    );
  }

  void scheduleAutoDismiss(String vehicleId, void Function() onDismiss) {
    _autoDismissTimers[vehicleId]?.cancel();
    _autoDismissTimers[vehicleId] = Timer(const Duration(seconds: 5), () {
      _autoDismissTimers.remove(vehicleId);
      onDismiss();
    });
  }

  void schedulePostSuccessRefresh(
    String vehicleId,
    Future<void> Function() onRefresh,
  ) {
    _postSuccessRefreshTimers[vehicleId]?.cancel();
    _postSuccessRefreshTimers[vehicleId] = Timer(
      const Duration(milliseconds: 1500),
      () async {
        _postSuccessRefreshTimers.remove(vehicleId);
        await onRefresh();
      },
    );
  }

  bool isPolling(String vehicleId) => _isPolling[vehicleId] == true;

  void beginPoll(String vehicleId) {
    _isPolling[vehicleId] = true;
    _lastPollTimes[vehicleId] = DateTime.now();
  }

  void endPoll(String vehicleId) {
    _isPolling[vehicleId] = false;
  }

  void recordEvent(String vehicleId) {
    _lastEventTimes[vehicleId] = DateTime.now();
  }

  DateTime lastPollTime(String vehicleId, DateTime fallback) =>
      _lastPollTimes[vehicleId] ?? fallback;

  DateTime lastEventTime(String vehicleId, DateTime fallback) =>
      _lastEventTimes[vehicleId] ?? fallback;
}
