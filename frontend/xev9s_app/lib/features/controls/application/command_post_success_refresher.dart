import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../vehicles/application/vehicle_status_provider.dart';
import '../domain/command.dart';
import '../domain/command_status.dart';
import 'command_session.dart';
import 'command_tracker_timers.dart';

class CommandPostSuccessRefresher {
  CommandPostSuccessRefresher({
    required this.ref,
    required this.timers,
    required this.getState,
    required this.setState,
    required this.onDismiss,
  });

  final Ref ref;
  final CommandTrackerTimers timers;
  final Map<String, CommandSession> Function() getState;
  final void Function(Map<String, CommandSession>) setState;
  final void Function(String vehicleId) onDismiss;

  Future<void> refreshOnSuccess(
    String vehicleId,
    Command finalCommand,
    CommandSession fallbackSession,
  ) async {
    try {
      final statusNotifier = ref.read(vehicleStatusProvider.notifier);
      await statusNotifier.refresh();
      if (statusNotifier.lastRefreshError != null) {
        final current = getState();
        setState({
          ...current,
          vehicleId: (current[vehicleId] ?? fallbackSession).copyWith(
            refreshFailed: true,
          ),
        });
      } else {
        final refreshed = ref.read(vehicleStatusProvider).value;
        if (refreshed != null &&
            refreshed.lastUpdatedAt.isBefore(finalCommand.requestedAt)) {
          _schedulePostSuccessRefresh(
            vehicleId,
            finalCommand.commandId,
            finalCommand.requestedAt,
          );
        }
        scheduleAutoDismiss(vehicleId, finalCommand.commandId);
      }
    } catch (_) {
      final current = getState();
      setState({
        ...current,
        vehicleId: (current[vehicleId] ?? fallbackSession).copyWith(
          refreshFailed: true,
        ),
      });
    }
  }

  Future<void> retryStatusRefresh(String vehicleId) async {
    final session = getState()[vehicleId];
    if (session == null) return;
    try {
      final statusNotifier = ref.read(vehicleStatusProvider.notifier);
      await statusNotifier.refresh();
      final hasRefreshError = statusNotifier.lastRefreshError != null;
      setState({
        ...getState(),
        vehicleId: session.copyWith(refreshFailed: hasRefreshError),
      });
      if (!hasRefreshError &&
          session.command?.status == CommandStatus.succeeded) {
        scheduleAutoDismiss(vehicleId, session.command!.commandId);
      }
    } catch (_) {
      setState({
        ...getState(),
        vehicleId: session.copyWith(refreshFailed: true),
      });
    }
  }

  void scheduleAutoDismiss(String vehicleId, String commandId) {
    timers.scheduleAutoDismiss(vehicleId, () {
      final current = getState()[vehicleId];
      if (current != null &&
          current.phase == CommandPhase.finished &&
          current.command?.commandId == commandId &&
          current.command?.status == CommandStatus.succeeded &&
          !current.refreshFailed) {
        onDismiss(vehicleId);
      }
    });
  }

  void _schedulePostSuccessRefresh(
    String vehicleId,
    String commandId,
    DateTime requestedAt, {
    int attempt = 1,
  }) {
    if (attempt > 3) return;
    timers.schedulePostSuccessRefresh(vehicleId, () async {
      final currentSession = getState()[vehicleId];
      if (currentSession == null ||
          currentSession.phase != CommandPhase.finished ||
          currentSession.command?.commandId != commandId) {
        return;
      }
      final currentStatus = ref.read(vehicleStatusProvider).value;
      if (currentStatus != null &&
          !currentStatus.lastUpdatedAt.isBefore(requestedAt)) {
        return;
      }
      try {
        await ref.read(vehicleStatusProvider.notifier).refresh();
        final updatedStatus = ref.read(vehicleStatusProvider).value;
        if (updatedStatus != null &&
            updatedStatus.lastUpdatedAt.isBefore(requestedAt)) {
          _schedulePostSuccessRefresh(
            vehicleId,
            commandId,
            requestedAt,
            attempt: attempt + 1,
          );
        }
      } catch (_) {}
    });
  }
}
