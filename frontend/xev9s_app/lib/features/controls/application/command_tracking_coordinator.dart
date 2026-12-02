import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../data/command_repository.dart';
import '../domain/command.dart';
import '../domain/command_status.dart';
import '../domain/command_status_machine.dart';
import '../presentation/providers/command_history_provider.dart';
import 'command_post_success_refresher.dart';
import 'command_session.dart';
import 'command_submit_helpers.dart';
import 'command_tracker_timers.dart';

class CommandTrackingCoordinator {
  CommandTrackingCoordinator({
    required this.ref,
    required this.timers,
    required this.getState,
    required this.setState,
    required this.onDismiss,
  }) : refresher = CommandPostSuccessRefresher(
         ref: ref,
         timers: timers,
         getState: getState,
         setState: setState,
         onDismiss: onDismiss,
       );

  final Ref ref;
  final CommandTrackerTimers timers;
  final Map<String, CommandSession> Function() getState;
  final void Function(Map<String, CommandSession>) setState;
  final void Function(String vehicleId) onDismiss;
  final CommandPostSuccessRefresher refresher;

  CommandRepository get _repository => ref.read(commandRepositoryProvider);

  void startTracking(String vehicleId, String commandId) {
    timers.startTracking(
      vehicleId,
      () => _onTrackingTick(vehicleId, commandId),
    );
  }

  void _onTrackingTick(String vehicleId, String commandId) {
    final state = getState();
    final session = state[vehicleId];
    if (session == null || session.phase != CommandPhase.tracking) {
      timers.disposeVehicle(vehicleId);
      return;
    }

    final now = DateTime.now();
    final startedAt = session.startedAt ?? session.command?.requestedAt ?? now;
    final elapsedSeconds = now.difference(startedAt).inSeconds;

    if (elapsedSeconds >= 600) {
      timers.disposeVehicle(vehicleId);
      setState({
        ...state,
        vehicleId: session.copyWith(waitingTooLong: true, stoppedWaiting: true),
      });
      return;
    }

    if (elapsedSeconds >= AppConstants.commandClientWaitLimitSeconds &&
        !session.waitingTooLong) {
      setState({...state, vehicleId: session.copyWith(waitingTooLong: true)});
    }

    final isPollingMode = AppConfig.realtimeMode == RealtimeMode.polling;
    final connState = ref.read(realtimeServiceProvider).currentConnectionState;
    final isDisconnected = connState != RealtimeConnectionState.connected;
    final pollElapsed = now
        .difference(timers.lastPollTime(vehicleId, now))
        .inSeconds;

    if (isPollingMode || isDisconnected) {
      if (pollElapsed >= AppConstants.commandPollIntervalSeconds) {
        pollCommand(vehicleId, commandId);
      }
    } else {
      final silenceElapsed = now
          .difference(timers.lastEventTime(vehicleId, now))
          .inSeconds;
      if (silenceElapsed >=
              AppConstants.commandSilenceBeforeSafetyPollSeconds &&
          pollElapsed >= AppConstants.commandPollIntervalSeconds) {
        pollCommand(vehicleId, commandId);
      }
    }
  }

  Future<void> pollCommand(String vehicleId, String commandId) async {
    if (timers.isPolling(vehicleId)) return;
    timers.beginPoll(vehicleId);
    try {
      final incoming = await _repository.getCommand(vehicleId, commandId);
      _applyCommandUpdate(vehicleId, incoming);
    } catch (_) {
      // Transient poll failures are safely swallowed
    } finally {
      timers.endPoll(vehicleId);
    }
  }

  void handleRealtimeEvent(RealtimeEvent event) {
    final incoming = parseRealtimeCommandEvent(event);
    if (incoming == null) return;
    timers.recordEvent(incoming.vehicleId);
    _applyCommandUpdate(incoming.vehicleId, incoming);
  }

  void handleResyncSignal() {
    for (final entry in getState().entries) {
      if (entry.value.phase == CommandPhase.tracking &&
          entry.value.command != null) {
        pollCommand(entry.key, entry.value.command!.commandId);
      }
    }
  }

  void _applyCommandUpdate(String vehicleId, Command incoming) {
    final state = getState();
    final session = state[vehicleId];
    if (session == null ||
        session.phase != CommandPhase.tracking ||
        session.command == null ||
        session.command!.commandId != incoming.commandId) {
      return;
    }
    final updated = CommandStatusMachine.apply(session.command!, incoming);
    if (updated.status.isFinal) {
      _handleFinalStatus(vehicleId, updated);
    } else {
      setState({...state, vehicleId: session.copyWith(command: updated)});
    }
  }

  Future<void> _handleFinalStatus(
    String vehicleId,
    Command finalCommand,
  ) async {
    timers.disposeVehicle(vehicleId);
    final session = getState()[vehicleId] ?? const CommandSession();
    setState({
      ...getState(),
      vehicleId: session.copyWith(
        phase: CommandPhase.finished,
        command: finalCommand,
        refreshFailed: false,
      ),
    });

    if (finalCommand.status == CommandStatus.succeeded) {
      await refresher.refreshOnSuccess(vehicleId, finalCommand, session);
    }
    try {
      ref.read(commandHistoryProvider.notifier).refresh();
    } catch (_) {}
  }
}
