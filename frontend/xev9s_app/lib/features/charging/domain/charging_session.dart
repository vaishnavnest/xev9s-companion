import 'package:equatable/equatable.dart';

import '../../vehicles/domain/vehicle_status.dart';

/// Historical or active EV charging session record.
class ChargingSession extends Equatable {
  const ChargingSession({
    required this.sessionId,
    required this.vehicleId,
    required this.startedAt,
    this.endedAt,
    this.durationSeconds,
    this.startBatteryPercent,
    this.endBatteryPercent,
    this.targetPercent,
    this.avgPowerKw,
    this.maxPowerKw,
    required this.status,
    this.interruptionReason,
  });

  final String sessionId;
  final String vehicleId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int? durationSeconds;
  final double? startBatteryPercent;
  final double? endBatteryPercent;
  final int? targetPercent;
  final double? avgPowerKw;
  final double? maxPowerKw;
  final ChargingState status;
  final String? interruptionReason;

  /// Whether session is actively in progress.
  bool get isActive =>
      (status == ChargingState.charging ||
          status == ChargingState.paused ||
          status == ChargingState.connected) &&
      endedAt == null;

  /// Whether session reached full/completed state.
  bool get isCompleted => status == ChargingState.completed;

  /// Whether session was prematurely interrupted.
  bool get isInterrupted => status == ChargingState.interrupted;

  factory ChargingSession.fromJson(Map<String, dynamic> json) {
    final sessionId = json['session_id'] as String? ?? '';
    final vehicleId = json['vehicle_id'] as String? ?? '';

    DateTime startedAt;
    final startStr = json['started_at'] as String?;
    if (startStr != null) {
      startedAt = DateTime.tryParse(startStr) ?? DateTime.now();
    } else {
      startedAt = DateTime.now();
    }

    DateTime? endedAt;
    final endStr = json['ended_at'] as String?;
    if (endStr != null) {
      endedAt = DateTime.tryParse(endStr);
    }

    final duration = (json['duration_seconds'] as num?)?.toInt();
    final startBattery =
        (json['starting_battery_percentage'] as num?)?.toDouble();
    final endBattery = (json['ending_battery_percentage'] as num?)?.toDouble();
    final target =
        ((json['final_target_percentage'] ?? json['target_percentage']) as num?)
            ?.round();
    final avgPower =
        ((json['average_charging_power_kw'] ?? json['charging_power_kw'])
                as num?)
            ?.toDouble();
    final maxPower = (json['peak_charging_power_kw'] as num?)?.toDouble();
    final status = ChargingState.fromString(json['status'] as String?);
    final interruptionReason = json['interruption_reason'] as String?;

    return ChargingSession(
      sessionId: sessionId,
      vehicleId: vehicleId,
      startedAt: startedAt,
      endedAt: endedAt,
      durationSeconds: duration,
      startBatteryPercent: startBattery,
      endBatteryPercent: endBattery,
      targetPercent: target,
      avgPowerKw: avgPower,
      maxPowerKw: maxPower,
      status: status,
      interruptionReason: interruptionReason,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'session_id': sessionId,
      'vehicle_id': vehicleId,
      'started_at': startedAt.toUtc().toIso8601String(),
      if (endedAt != null) 'ended_at': endedAt!.toUtc().toIso8601String(),
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      if (startBatteryPercent != null)
        'starting_battery_percentage': startBatteryPercent,
      if (endBatteryPercent != null)
        'ending_battery_percentage': endBatteryPercent,
      if (targetPercent != null) 'target_percentage': targetPercent,
      if (avgPowerKw != null) 'average_charging_power_kw': avgPowerKw,
      if (maxPowerKw != null) 'peak_charging_power_kw': maxPowerKw,
      'status': status.wireValue,
      if (interruptionReason != null)
        'interruption_reason': interruptionReason,
    };
  }

  @override
  List<Object?> get props => [
    sessionId,
    vehicleId,
    startedAt,
    endedAt,
    durationSeconds,
    startBatteryPercent,
    endBatteryPercent,
    targetPercent,
    avgPowerKw,
    maxPowerKw,
    status,
    interruptionReason,
  ];
}
