import 'package:equatable/equatable.dart';

import '../../vehicles/domain/vehicle_status.dart';
import 'charging_schedule.dart';

/// Live charging overview snapshot from GET /vehicles/{id}/charging or charging.updated.
class ChargingOverview extends Equatable {
  const ChargingOverview({
    required this.state,
    this.batteryPercent,
    this.targetPercent,
    this.powerKw,
    this.sessionDurationSeconds,
    this.schedule,
    this.currentSessionId,
    this.timezone = 'UTC',
    this.stopChargingAtTarget = true,
  });

  final ChargingState state;
  final double? batteryPercent;
  final int? targetPercent;
  final double? powerKw;
  final int? sessionDurationSeconds;
  final ChargingSchedule? schedule;
  final String? currentSessionId;
  final String timezone;
  final bool stopChargingAtTarget;

  factory ChargingOverview.fromJson(Map<String, dynamic> json) {
    final eventMap = json['event'] is Map<String, dynamic>
        ? json['event'] as Map<String, dynamic>
        : null;
    final sessionMap = json['session'] is Map<String, dynamic>
        ? json['session'] as Map<String, dynamic>
        : (json['active_session'] is Map<String, dynamic>
              ? json['active_session'] as Map<String, dynamic>
              : null);

    final isPreferencesPayload =
        json.containsKey('target_percentage') ||
        json.containsKey('schedule_enabled');

    final rawState =
        (sessionMap?['status'] ??
                eventMap?['event_type'] ??
                (isPreferencesPayload ? 'NOT_CONNECTED' : null))
            as String?;
    final state = ChargingState.fromString(rawState);

    final battery =
        (json['battery_percentage'] ??
                eventMap?['battery_percentage'] ??
                sessionMap?['ending_battery_percentage'] ??
                sessionMap?['starting_battery_percentage'])
            as num?;
    final target =
        (json['target_percentage'] ??
                sessionMap?['final_target_percentage'] ??
                sessionMap?['target_percentage'])
            as num?;
    final power =
        (json['charging_power_kw'] ??
                eventMap?['charging_power_kw'] ??
                sessionMap?['charging_power_kw'])
            as num?;
    final duration = sessionMap?['duration_seconds'] as num?;

    final schedule = json.containsKey('schedule_enabled')
        ? ChargingSchedule.fromJson(json)
        : null;

    final currentSession = sessionMap?['session_id'] as String?;
    final timezone = (json['timezone'] as String?)?.trim();
    final stopAtTarget = json['stop_charging_at_target'] as bool?;

    return ChargingOverview(
      state: state,
      batteryPercent: battery?.toDouble(),
      targetPercent: target?.round(),
      powerKw: power?.toDouble(),
      sessionDurationSeconds: duration?.toInt(),
      schedule: schedule,
      currentSessionId: currentSession,
      timezone: (timezone != null && timezone.isNotEmpty) ? timezone : 'UTC',
      stopChargingAtTarget: stopAtTarget ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    final scheduleJson = schedule?.toJson();
    return {
      if (batteryPercent != null) 'battery_percentage': batteryPercent,
      if (targetPercent != null) 'target_percentage': targetPercent,
      if (powerKw != null) 'charging_power_kw': powerKw,
      if (scheduleJson != null) ...scheduleJson,
      'timezone': timezone,
      'stop_charging_at_target': stopChargingAtTarget,
      if (currentSessionId != null || sessionDurationSeconds != null)
        'active_session': {
          if (currentSessionId != null) 'session_id': currentSessionId,
          'status': state.wireValue,
          if (sessionDurationSeconds != null)
            'duration_seconds': sessionDurationSeconds,
        },
    };
  }

  ChargingOverview copyWith({
    ChargingState? state,
    double? batteryPercent,
    int? targetPercent,
    double? powerKw,
    int? sessionDurationSeconds,
    ChargingSchedule? schedule,
    String? currentSessionId,
    bool clearCurrentSessionId = false,
    String? timezone,
    bool? stopChargingAtTarget,
  }) {
    return ChargingOverview(
      state: state ?? this.state,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      targetPercent: targetPercent ?? this.targetPercent,
      powerKw: powerKw ?? this.powerKw,
      sessionDurationSeconds:
          sessionDurationSeconds ?? this.sessionDurationSeconds,
      schedule: schedule ?? this.schedule,
      currentSessionId: clearCurrentSessionId
          ? null
          : (currentSessionId ?? this.currentSessionId),
      timezone: timezone ?? this.timezone,
      stopChargingAtTarget: stopChargingAtTarget ?? this.stopChargingAtTarget,
    );
  }

  @override
  List<Object?> get props => [
    state,
    batteryPercent,
    targetPercent,
    powerKw,
    sessionDurationSeconds,
    schedule,
    currentSessionId,
    timezone,
    stopChargingAtTarget,
  ];
}
