import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../../core/utils/id_generator.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/command_repository.dart';
import '../domain/command_type.dart';
import 'command_session.dart';
import 'command_submit_helpers.dart';
import 'command_tracker_timers.dart';
import 'command_tracking_coordinator.dart';

/// Single source of truth for remote command execution and tracking (UC-05).
/// Maps vehicleId -> CommandSession so tracking survives tab navigation and
/// vehicle switching without cancellation.
class CommandTrackerNotifier extends Notifier<Map<String, CommandSession>> {
  late CommandRepository _repository;
  late IdGenerator _idGenerator;
  late CommandTrackerTimers _timers;
  late CommandTrackingCoordinator _coordinator;

  @override
  Map<String, CommandSession> build() {
    _repository = ref.watch(commandRepositoryProvider);
    _idGenerator = ref.watch(idGeneratorProvider);
    _timers = CommandTrackerTimers();
    _coordinator = CommandTrackingCoordinator(
      ref: ref,
      timers: _timers,
      getState: () => state,
      setState: (next) => state = next,
      onDismiss: dismiss,
    );

    ref.listen(authControllerProvider, (previous, next) {
      if (next is AuthUnauthenticated) {
        _timers.disposeAll();
        state = {};
      }
    });

    ref.listen(selectedVehicleProvider, (previous, next) {
      if (next != null && next.isNotEmpty) {
        final currentSession = state[next];
        if (currentSession == null ||
            currentSession.phase == CommandPhase.idle) {
          resume(next);
        }
      }
    });

    final realtimeService = ref.watch(realtimeServiceProvider);
    final eventsSub = realtimeService.events.listen((event) {
      if (event.type == RealtimeEventType.commandUpdated) {
        _coordinator.handleRealtimeEvent(event);
      }
    });
    final resyncSub = realtimeService.onResync.listen(
      (_) => _coordinator.handleResyncSignal(),
    );

    ref.onDispose(() {
      eventsSub.cancel();
      resyncSub.cancel();
      _timers.disposeAll();
    });

    final initialVehicleId = ref.watch(selectedVehicleProvider);
    if (initialVehicleId != null && initialVehicleId.isNotEmpty) {
      Future.microtask(() => resume(initialVehicleId));
    }
    return {};
  }

  /// Submits a new user remote command.
  /// Refuses submission if a command is already submitting or actively tracking.
  Future<void> submit(String vehicleId, CommandType type) async {
    final session = state[vehicleId] ?? const CommandSession();
    if (session.phase == CommandPhase.submitting ||
        session.phase == CommandPhase.tracking) {
      return;
    }
    await executeCommandSubmission(
      repository: _repository,
      vehicleId: vehicleId,
      session: session,
      idempotencyKey: _idGenerator.generate(),
      type: type,
      resetFlags: true,
      getState: () => state,
      setState: (next) => state = next,
      onStartTracking: _coordinator.startTracking,
      onResume: resume,
    );
  }

  /// Re-attempts submission from submitUnconfirmed state using the SAME stored idempotency key.
  Future<void> confirmUnconfirmedRetry(String vehicleId) async {
    final session = state[vehicleId];
    if (session == null || session.phase != CommandPhase.submitUnconfirmed) {
      return;
    }
    await executeCommandSubmission(
      repository: _repository,
      vehicleId: vehicleId,
      session: session,
      idempotencyKey: session.idempotencyKey ?? _idGenerator.generate(),
      type: session.lastAttemptedType ?? CommandType.unknown,
      resetFlags: false,
      getState: () => state,
      setState: (next) => state = next,
      onStartTracking: _coordinator.startTracking,
      onResume: resume,
    );
  }

  /// Retries a finished FAILED or TIMED_OUT command with a NEW idempotency key.
  Future<void> retry(String vehicleId) async {
    final session = state[vehicleId];
    if (session == null || session.phase != CommandPhase.finished) return;
    final type = session.command?.commandType ?? session.lastAttemptedType;
    if (type == null || type == CommandType.unknown) return;
    await submit(vehicleId, type);
  }

  /// Dismisses a completed (finished) command session back to idle.
  void dismiss(String vehicleId) {
    if (state[vehicleId] == null) return;
    _timers.disposeVehicle(vehicleId);
    state = {...state, vehicleId: const CommandSession()};
  }

  /// Attempts to resume tracking a pending command on page build / vehicle change / login.
  Future<void> resume(String vehicleId) async {
    try {
      final paged = await _repository.listCommands(
        vehicleId,
        page: 1,
        pageSize: 5,
      );
      if (paged.items.isEmpty) return;
      final newest = paged.items.first;
      if (!newest.status.isFinal &&
          DateTime.now().difference(newest.requestedAt) <=
              const Duration(
                minutes: AppConstants.commandResumeWindowMinutes,
              )) {
        state = {
          ...state,
          vehicleId: CommandSession(
            command: newest,
            phase: CommandPhase.tracking,
            startedAt: newest.requestedAt,
            lastAttemptedType: newest.commandType,
          ),
        };
        _coordinator.startTracking(vehicleId, newest.commandId);
      }
    } catch (_) {}
  }

  /// Triggers an immediate REST poll for the tracked command.
  Future<void> refreshTrackedCommand(String vehicleId) async {
    final session = state[vehicleId];
    if (session == null ||
        session.phase != CommandPhase.tracking ||
        session.command == null) {
      return;
    }
    await _coordinator.pollCommand(vehicleId, session.command!.commandId);
  }

  /// Re-attempts refreshing the vehicle status after a failed refresh upon SUCCEEDED command.
  Future<void> retryVehicleStatusRefresh(String vehicleId) =>
      _coordinator.refresher.retryStatusRefresh(vehicleId);
}

/// Global provider for the remote command tracker.
final commandTrackerProvider =
    NotifierProvider<CommandTrackerNotifier, Map<String, CommandSession>>(
      CommandTrackerNotifier.new,
    );
