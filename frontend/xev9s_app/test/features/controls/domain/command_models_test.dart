import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/controls/domain/command.dart';
import 'package:xev9s_app/features/controls/domain/command_status.dart';
import 'package:xev9s_app/features/controls/domain/command_type.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';

void main() {
  group('CommandType Enum', () {
    test('toApi and fromApi wire conversion', () {
      expect(CommandType.lock.toApi(), 'LOCK');
      expect(CommandType.unlock.toApi(), 'UNLOCK');
      expect(CommandType.startPreconditioning.toApi(), 'START_PRECONDITIONING');
      expect(CommandType.stopPreconditioning.toApi(), 'STOP_PRECONDITIONING');
      expect(CommandType.unknown.toApi(), 'UNKNOWN');

      expect(CommandType.fromApi('LOCK'), CommandType.lock);
      expect(CommandType.fromApi('unlock'), CommandType.unlock);
      expect(CommandType.fromApi('START_PRECONDITIONING'),
          CommandType.startPreconditioning);
      expect(CommandType.fromApi('stop_preconditioning'),
          CommandType.stopPreconditioning);
      expect(CommandType.fromApi('start_cabin_preconditioning'),
          CommandType.startPreconditioning);
      expect(CommandType.fromApi('stop_cabin_preconditioning'),
          CommandType.stopPreconditioning);
      expect(CommandType.lock.toBackendOperation(), 'lock');
      expect(CommandType.startPreconditioning.toBackendOperation(),
          'start_cabin_preconditioning');
      expect(CommandType.fromApi('NON_EXISTENT'), CommandType.unknown);
      expect(CommandType.fromApi(null), CommandType.unknown);
      expect(CommandType.fromApi(''), CommandType.unknown);
    });

    test('human labels', () {
      expect(CommandType.lock.label, 'Lock');
      expect(CommandType.unlock.label, 'Unlock');
      expect(CommandType.startPreconditioning.label, 'Start climate');
      expect(CommandType.stopPreconditioning.label, 'Stop climate');
      expect(CommandType.unknown.label, 'Unknown');
    });
  });

  group('CommandStatus Enum', () {
    test('toApi, fromApi, isFinal, rank and label', () {
      expect(CommandStatus.submitted.toApi(), 'SUBMITTED');
      expect(CommandStatus.accepted.toApi(), 'ACCEPTED');
      expect(CommandStatus.executing.toApi(), 'EXECUTING');
      expect(CommandStatus.succeeded.toApi(), 'SUCCEEDED');
      expect(CommandStatus.failed.toApi(), 'FAILED');
      expect(CommandStatus.timedOut.toApi(), 'TIMED_OUT');
      expect(CommandStatus.unknown.toApi(), 'UNKNOWN');

      expect(CommandStatus.fromApi('SUBMITTED'), CommandStatus.submitted);
      expect(CommandStatus.fromApi('accepted'), CommandStatus.accepted);
      expect(CommandStatus.fromApi('EXECUTING'), CommandStatus.executing);
      expect(CommandStatus.fromApi('SUCCEEDED'), CommandStatus.succeeded);
      expect(CommandStatus.fromApi('failed'), CommandStatus.failed);
      expect(CommandStatus.fromApi('TIMED_OUT'), CommandStatus.timedOut);
      expect(CommandStatus.fromApi('OTHER'), CommandStatus.unknown);
      expect(CommandStatus.fromApi(null), CommandStatus.unknown);

      expect(CommandStatus.submitted.isFinal, isFalse);
      expect(CommandStatus.accepted.isFinal, isFalse);
      expect(CommandStatus.executing.isFinal, isFalse);
      expect(CommandStatus.succeeded.isFinal, isTrue);
      expect(CommandStatus.failed.isFinal, isTrue);
      expect(CommandStatus.timedOut.isFinal, isTrue);
      expect(CommandStatus.unknown.isFinal, isFalse);

      expect(CommandStatus.submitted.rank, 0);
      expect(CommandStatus.accepted.rank, 1);
      expect(CommandStatus.executing.rank, 2);
      expect(CommandStatus.succeeded.rank, 3);
      expect(CommandStatus.failed.rank, 3);
      expect(CommandStatus.timedOut.rank, 3);
      expect(CommandStatus.unknown.rank, -1);
    });
  });

  group('Command Model', () {
    final now = DateTime.parse('2026-11-24T12:00:00Z');

    test('parses complete valid json', () {
      final json = {
        'command_id': 'cmd_7731',
        'vehicle_id': 'veh_9S0001',
        'operation': 'LOCK',
        'status': 'SUCCEEDED',
        'requested_at': '2026-11-24T12:00:00Z',
        'completed_at': '2026-11-24T12:00:03Z',
        'failure_reason': null,
        'resulting_state': {
          'lock_state': 'LOCKED',
          'preconditioning_state': 'INACTIVE',
        },
      };

      final cmd = Command.fromJson(json);
      expect(cmd.commandId, 'cmd_7731');
      expect(cmd.vehicleId, 'veh_9S0001');
      expect(cmd.commandType, CommandType.lock);
      expect(cmd.status, CommandStatus.succeeded);
      expect(cmd.requestedAt, now);
      expect(cmd.completedAt, DateTime.parse('2026-11-24T12:00:03Z'));
      expect(cmd.failureReason, isNull);
      expect(cmd.resultingState?.lockState, LockState.locked);
      expect(cmd.resultingState?.preconditioningState,
          PreconditioningState.inactive);
    });

    test('parses backend snake_case CommandResponse json', () {
      final json = {
        'command_id': 'cmd_backend_1',
        'vehicle_id': 'XEV-DEMO-001',
        'operation': 'start_cabin_preconditioning',
        'status': 'succeeded',
        'requested_at': '2026-11-24T12:00:00Z',
        'completed_at': '2026-11-24T12:00:05Z',
        'failure_reason': null,
      };

      final cmd = Command.fromJson(json);
      expect(cmd.commandId, 'cmd_backend_1');
      expect(cmd.vehicleId, 'XEV-DEMO-001');
      expect(cmd.commandType, CommandType.startPreconditioning);
      expect(cmd.status, CommandStatus.succeeded);
      expect(cmd.requestedAt, now);
      expect(cmd.completedAt, DateTime.parse('2026-11-24T12:00:05Z'));
      expect(cmd.failureReason, isNull);
    });

    test('tolerates unknown enum strings without throwing', () {
      final json = {
        'command_id': 'cmd_9999',
        'vehicle_id': 'veh_9S0001',
        'operation': 'HONK_HORN',
        'status': 'PROCESSING',
        'requested_at': '2026-11-24T12:00:00Z',
      };

      final cmd = Command.fromJson(json);
      expect(cmd.commandType, CommandType.unknown);
      expect(cmd.status, CommandStatus.unknown);
    });

    test('throws FormatException on missing required fields', () {
      // Missing command_id
      expect(
        () => Command.fromJson({
          'vehicle_id': 'veh_1',
          'operation': 'LOCK',
          'status': 'SUBMITTED',
          'requested_at': '2026-11-24T12:00:00Z',
        }),
        throwsFormatException,
      );

      // Missing vehicle_id
      expect(
        () => Command.fromJson({
          'command_id': 'cmd_1',
          'operation': 'LOCK',
          'status': 'SUBMITTED',
          'requested_at': '2026-11-24T12:00:00Z',
        }),
        throwsFormatException,
      );

      // Missing operation
      expect(
        () => Command.fromJson({
          'command_id': 'cmd_1',
          'vehicle_id': 'veh_1',
          'status': 'SUBMITTED',
          'requested_at': '2026-11-24T12:00:00Z',
        }),
        throwsFormatException,
      );

      // Missing status
      expect(
        () => Command.fromJson({
          'command_id': 'cmd_1',
          'vehicle_id': 'veh_1',
          'operation': 'LOCK',
          'requested_at': '2026-11-24T12:00:00Z',
        }),
        throwsFormatException,
      );

      // Missing requested_at
      expect(
        () => Command.fromJson({
          'command_id': 'cmd_1',
          'vehicle_id': 'veh_1',
          'operation': 'LOCK',
          'status': 'SUBMITTED',
        }),
        throwsFormatException,
      );

      // Invalid requested_at
      expect(
        () => Command.fromJson({
          'command_id': 'cmd_1',
          'vehicle_id': 'veh_1',
          'operation': 'LOCK',
          'status': 'SUBMITTED',
          'requested_at': 'not-a-date',
        }),
        throwsFormatException,
      );
    });

    test('toJson and copyWith operate properly', () {
      final cmd = Command(
        commandId: 'cmd_1',
        vehicleId: 'veh_1',
        commandType: CommandType.unlock,
        status: CommandStatus.executing,
        requestedAt: now,
      );

      final copy = cmd.copyWith(status: CommandStatus.succeeded);
      expect(copy.status, CommandStatus.succeeded);
      expect(copy.commandId, 'cmd_1');

      final json = copy.toJson();
      expect(json['command_id'], 'cmd_1');
      expect(json['status'], 'SUCCEEDED');
      expect(json['operation'], 'UNLOCK');
    });
  });
}
