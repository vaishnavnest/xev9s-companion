import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../data/command_repository.dart';
import '../domain/command.dart';
import '../domain/command_type.dart';
import 'command_session.dart';

class SubmitErrorOutcome {
  const SubmitErrorOutcome({required this.session, this.shouldResume = false});

  final CommandSession session;
  final bool shouldResume;
}

SubmitErrorOutcome resolveSubmitError(
  CommandSession session,
  Object error,
  String idempotencyKey,
  CommandType type,
) {
  if (error is AppError) {
    final isCommandInProgress =
        error.code == ApiErrorCode.commandInProgress ||
        (error.httpStatus == 409 &&
            error.code != ApiErrorCode.vehicleOffline &&
            !error.message.toLowerCase().contains('offline'));
    if (isCommandInProgress) {
      return SubmitErrorOutcome(
        session: session.copyWith(phase: CommandPhase.idle, error: error),
        shouldResume: true,
      );
    }

    if (error.kind == AppErrorKind.noConnection ||
        error.kind == AppErrorKind.timeout) {
      return SubmitErrorOutcome(
        session: session.copyWith(
          phase: CommandPhase.submitUnconfirmed,
          idempotencyKey: idempotencyKey,
          lastAttemptedType: type,
          error: error,
        ),
      );
    }

    return SubmitErrorOutcome(
      session: session.copyWith(phase: CommandPhase.idle, error: error),
    );
  }

  return SubmitErrorOutcome(
    session: session.copyWith(
      phase: CommandPhase.submitUnconfirmed,
      idempotencyKey: idempotencyKey,
      lastAttemptedType: type,
      error: AppError.noConnection(
        "We couldn't confirm that the request was sent.",
      ),
    ),
  );
}

Future<void> executeCommandSubmission({
  required CommandRepository repository,
  required String vehicleId,
  required CommandSession session,
  required String idempotencyKey,
  required CommandType type,
  required bool resetFlags,
  required Map<String, CommandSession> Function() getState,
  required void Function(Map<String, CommandSession>) setState,
  required void Function(String vehicleId, String commandId) onStartTracking,
  required Future<void> Function(String vehicleId) onResume,
}) async {
  final now = DateTime.now();
  setState({
    ...getState(),
    vehicleId: session.copyWith(
      phase: CommandPhase.submitting,
      idempotencyKey: idempotencyKey,
      lastAttemptedType: type,
      startedAt: now,
      clearError: true,
      waitingTooLong: resetFlags ? false : session.waitingTooLong,
      stoppedWaiting: resetFlags ? false : session.stoppedWaiting,
      refreshFailed: resetFlags ? false : session.refreshFailed,
    ),
  });

  try {
    final response = await repository.submit(
      vehicleId,
      type,
      idempotencyKey: idempotencyKey,
    );
    final current = getState();
    setState({
      ...current,
      vehicleId: (current[vehicleId] ?? session).copyWith(
        command: response,
        phase: CommandPhase.tracking,
        startedAt: now,
        clearError: true,
      ),
    });
    onStartTracking(vehicleId, response.commandId);
  } catch (e) {
    final current = getState();
    final outcome = resolveSubmitError(
      current[vehicleId] ?? session,
      e,
      idempotencyKey,
      type,
    );
    setState({...current, vehicleId: outcome.session});
    if (outcome.shouldResume) await onResume(vehicleId);
  }
}

Command? parseRealtimeCommandEvent(RealtimeEvent event) {
  if (event.rawData == null) return null;
  try {
    final map = Map<String, dynamic>.from(event.rawData!);
    if (!map.containsKey('vehicle_id') || map['vehicle_id'] == null) {
      map['vehicle_id'] = event.vehicleId;
    }
    return Command.fromJson(map);
  } catch (_) {
    return null;
  }
}
