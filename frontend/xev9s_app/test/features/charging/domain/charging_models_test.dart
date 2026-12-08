import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/charging/domain/charging_overview.dart';
import 'package:xev9s_app/features/charging/domain/charging_schedule.dart';
import 'package:xev9s_app/features/charging/domain/charging_session.dart';
import 'package:xev9s_app/features/charging/domain/day_of_week.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';

void main() {
  group('DayOfWeek enum', () {
    test('maps to and from API wire format', () {
      expect(DayOfWeek.mon.toApi(), 'MON');
      expect(DayOfWeek.tue.toApi(), 'TUE');
      expect(DayOfWeek.wed.toApi(), 'WED');
      expect(DayOfWeek.thu.toApi(), 'THU');
      expect(DayOfWeek.fri.toApi(), 'FRI');
      expect(DayOfWeek.sat.toApi(), 'SAT');
      expect(DayOfWeek.sun.toApi(), 'SUN');
      expect(DayOfWeek.unknown.toApi(), 'UNKNOWN');

      expect(DayOfWeek.fromApi('MON'), DayOfWeek.mon);
      expect(DayOfWeek.fromApi('mon'), DayOfWeek.mon);
      expect(DayOfWeek.fromApi('FRI'), DayOfWeek.fri);
      expect(DayOfWeek.fromApi('INVALID'), DayOfWeek.unknown);
      expect(DayOfWeek.fromApi(null), DayOfWeek.unknown);
    });
  });

  group('ScheduleTime value object', () {
    test('parses zero-padded and valid 24h strings', () {
      final t1 = ScheduleTime.parse('22:00');
      expect(t1.hour, 22);
      expect(t1.minute, 0);
      expect(t1.toApi(), '22:00');

      final t2 = ScheduleTime.parse('06:05');
      expect(t2.hour, 6);
      expect(t2.minute, 5);
      expect(t2.toApi(), '06:05');
    });

    test('throws FormatException on malformed time strings', () {
      expect(() => ScheduleTime.parse('25:00'), throwsFormatException);
      expect(() => ScheduleTime.parse('12:60'), throwsFormatException);
      expect(() => ScheduleTime.parse('8:30'), throwsFormatException);
      expect(() => ScheduleTime.parse('invalid'), throwsFormatException);
      expect(() => ScheduleTime.parse(''), throwsFormatException);
    });

    test('tryParse safely handles null and invalid strings', () {
      expect(ScheduleTime.tryParse(null), isNull);
      expect(ScheduleTime.tryParse('invalid'), isNull);
      expect(ScheduleTime.tryParse('14:30'), const ScheduleTime(hour: 14, minute: 30));
    });
  });

  group('ChargingSchedule model', () {
    test('fromJson and toJson with zero-padded times and day mapping', () {
      final json = {
        'schedule_enabled': true,
        'scheduled_start_time': '22:00',
        'scheduled_end_time': '06:00',
        'scheduled_days': ['MON', 'TUE', 'WED', 'THU', 'FRI'],
      };

      final schedule = ChargingSchedule.fromJson(json);
      expect(schedule.enabled, isTrue);
      expect(schedule.startTime, const ScheduleTime(hour: 22, minute: 0));
      expect(schedule.endTime, const ScheduleTime(hour: 6, minute: 0));
      expect(schedule.daysOfWeek, {
        DayOfWeek.mon,
        DayOfWeek.tue,
        DayOfWeek.wed,
        DayOfWeek.thu,
        DayOfWeek.fri,
      });

      final serialized = schedule.toJson();
      expect(serialized['schedule_enabled'], isTrue);
      expect(serialized['scheduled_start_time'], '22:00');
      expect(serialized['scheduled_end_time'], '06:00');
      expect(serialized['scheduled_days'], ['MON', 'TUE', 'WED', 'THU', 'FRI']);
    });

    test('handles empty and null fields gracefully', () {
      final schedule = ChargingSchedule.fromJson({'schedule_enabled': false});
      expect(schedule.enabled, isFalse);
      expect(schedule.startTime, isNull);
      expect(schedule.endTime, isNull);
      expect(schedule.daysOfWeek, isEmpty);
    });

    test('throws FormatException if time strings in json are malformed', () {
      expect(
        () => ChargingSchedule.fromJson({
          'schedule_enabled': true,
          'scheduled_start_time': 'invalid',
        }),
        throwsFormatException,
      );
    });
  });

  group('ChargingOverview model', () {
    test('deserializes complete json payload', () {
      final json = {
        'battery_percentage': 64.0,
        'target_percentage': 80,
        'charging_power_kw': 11.2,
        'schedule_enabled': true,
        'scheduled_start_time': '22:00',
        'scheduled_end_time': '06:00',
        'scheduled_days': ['MON', 'FRI'],
        'active_session': {
          'session_id': 'chs_0042',
          'status': 'CHARGING',
          'duration_seconds': 1260,
        },
      };

      final overview = ChargingOverview.fromJson(json);
      expect(overview.state, ChargingState.charging);
      expect(overview.batteryPercent, 64.0);
      expect(overview.targetPercent, 80);
      expect(overview.powerKw, 11.2);
      expect(overview.sessionDurationSeconds, 1260);
      expect(overview.schedule?.enabled, isTrue);
      expect(overview.currentSessionId, 'chs_0042');

      final serialized = overview.toJson();
      expect(serialized['active_session']['status'], 'CHARGING');
      expect(serialized['battery_percentage'], 64.0);
      expect(serialized['target_percentage'], 80);
      expect(serialized['charging_power_kw'], 11.2);
    });

    test('handles nulls and unknown charging state', () {
      final overview = ChargingOverview.fromJson({
        'active_session': {'status': 'SOME_NEW_STATE'},
      });
      expect(overview.state, ChargingState.unknown);
      expect(overview.batteryPercent, isNull);
      expect(overview.targetPercent, isNull);
      expect(overview.powerKw, isNull);
      expect(overview.sessionDurationSeconds, isNull);
      expect(overview.schedule, isNull);
      expect(overview.currentSessionId, isNull);
    });

    test('parses active_session from GET /vehicles/{id}/charging payload', () {
      final overview = ChargingOverview.fromJson({
        'vehicle_id': 'XEV-DEMO-001',
        'target_percentage': 85.0,
        'schedule_enabled': false,
        'scheduled_days': <String>[],
        'timezone': 'Asia/Kolkata',
        'stop_charging_at_target': true,
        'active_session': {
          'session_id': 'session-active',
          'vehicle_id': 'XEV-DEMO-001',
          'started_at': '2026-11-23T10:00:00Z',
          'starting_battery_percentage': 20.0,
          'ending_battery_percentage': 55.0,
          'target_percentage': 85.0,
          'charging_power_kw': 11.2,
          'duration_seconds': 1800,
          'status': 'active',
        },
      });

      expect(overview.state, ChargingState.charging);
      expect(overview.targetPercent, 85);
      expect(overview.batteryPercent, 55.0);
      expect(overview.powerKw, 11.2);
      expect(overview.sessionDurationSeconds, 1800);
      expect(overview.currentSessionId, 'session-active');
      expect(overview.timezone, 'Asia/Kolkata');

      final idleOverview = ChargingOverview.fromJson({
        'vehicle_id': 'XEV-DEMO-001',
        'target_percentage': 80.0,
        'schedule_enabled': false,
        'scheduled_days': <String>[],
        'timezone': 'UTC',
        'stop_charging_at_target': true,
        'active_session': null,
      });

      expect(idleOverview.state, ChargingState.notConnected);
      expect(idleOverview.batteryPercent, isNull);
      expect(idleOverview.powerKw, isNull);
      expect(idleOverview.sessionDurationSeconds, isNull);
      expect(idleOverview.currentSessionId, isNull);
    });
  });

  group('ChargingSession model', () {
    test('evaluates isActive, isCompleted, isInterrupted correctly', () {
      final active = ChargingSession(
        sessionId: 's1',
        vehicleId: 'v1',
        startedAt: DateTime.parse('2026-11-20T10:00:00Z'),
        endedAt: null,
        status: ChargingState.charging,
      );
      expect(active.isActive, isTrue);
      expect(active.isCompleted, isFalse);
      expect(active.isInterrupted, isFalse);

      final completed = ChargingSession(
        sessionId: 's2',
        vehicleId: 'v1',
        startedAt: DateTime.parse('2026-11-20T10:00:00Z'),
        endedAt: DateTime.parse('2026-11-20T12:00:00Z'),
        status: ChargingState.completed,
      );
      expect(completed.isActive, isFalse);
      expect(completed.isCompleted, isTrue);
      expect(completed.isInterrupted, isFalse);

      final interrupted = ChargingSession(
        sessionId: 's3',
        vehicleId: 'v1',
        startedAt: DateTime.parse('2026-11-20T10:00:00Z'),
        endedAt: DateTime.parse('2026-11-20T10:30:00Z'),
        status: ChargingState.interrupted,
        interruptionReason: 'Connector unlatched',
      );
      expect(interrupted.isActive, isFalse);
      expect(interrupted.isCompleted, isFalse);
      expect(interrupted.isInterrupted, isTrue);
    });

    test('deserializes and serializes session json', () {
      final json = {
        'session_id': 'chs_101',
        'vehicle_id': 'veh_9S0001',
        'started_at': '2026-11-20T10:00:00.000Z',
        'ended_at': '2026-11-20T11:45:00.000Z',
        'duration_seconds': 6300,
        'starting_battery_percentage': 20.0,
        'ending_battery_percentage': 80.0,
        'target_percentage': 80,
        'average_charging_power_kw': 10.8,
        'peak_charging_power_kw': 11.2,
        'status': 'COMPLETED',
      };

      final session = ChargingSession.fromJson(json);
      expect(session.sessionId, 'chs_101');
      expect(session.startBatteryPercent, 20.0);
      expect(session.endBatteryPercent, 80.0);
      expect(session.status, ChargingState.completed);

      final serialized = session.toJson();
      expect(serialized['session_id'], 'chs_101');
      expect(serialized['status'], 'COMPLETED');
    });
  });
}
