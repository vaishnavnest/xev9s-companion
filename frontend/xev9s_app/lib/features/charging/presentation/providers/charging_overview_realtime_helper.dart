import '../../../vehicles/domain/realtime_event.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../../domain/charging_overview.dart';

/// Merges an incoming `charging.updated` [RealtimeEvent] with [previous]
/// [ChargingOverview], preserving omitted preference/session fields and
/// guarding against stale target overrides.
({ChargingOverview overview, bool invalidateSessions})?
mergeRealtimeChargingOverview({
  required RealtimeEvent event,
  required ChargingOverview? previous,
  required DateTime? lastUpdated,
}) {
  final raw = event.rawData;
  if (raw == null) return null;

  final incoming = ChargingOverview.fromJson(raw);
  if (previous == null) {
    return (overview: incoming, invalidateSessions: false);
  }

  final wasActiveOrConnected =
      previous.state == ChargingState.charging ||
      previous.state == ChargingState.paused ||
      previous.state == ChargingState.connected;
  final isNowFinished =
      incoming.state == ChargingState.completed ||
      incoming.state == ChargingState.interrupted ||
      incoming.state == ChargingState.notConnected;

  final sessionFinished = wasActiveOrConnected && isNowFinished;
  final sessionChanged =
      incoming.currentSessionId != null &&
      previous.currentSessionId != null &&
      incoming.currentSessionId != previous.currentSessionId;

  final isStaleTarget =
      lastUpdated != null &&
      event.timestamp.isBefore(lastUpdated) &&
      previous.targetPercent != null &&
      incoming.targetPercent != previous.targetPercent;

  final effective = incoming.copyWith(
    batteryPercent: incoming.batteryPercent ?? previous.batteryPercent,
    targetPercent: (isStaleTarget || incoming.targetPercent == null)
        ? previous.targetPercent
        : incoming.targetPercent,
    powerKw: incoming.powerKw ?? previous.powerKw,
    sessionDurationSeconds:
        incoming.sessionDurationSeconds ?? previous.sessionDurationSeconds,
    schedule: incoming.schedule ?? previous.schedule,
    currentSessionId: sessionFinished
        ? null
        : (incoming.currentSessionId ?? previous.currentSessionId),
    clearCurrentSessionId: sessionFinished,
    timezone: raw.containsKey('timezone')
        ? incoming.timezone
        : previous.timezone,
    stopChargingAtTarget: raw.containsKey('stop_charging_at_target')
        ? incoming.stopChargingAtTarget
        : previous.stopChargingAtTarget,
  );

  return (
    overview: effective,
    invalidateSessions: sessionFinished || sessionChanged,
  );
}

/// Reconciles a `vehicle.status` [RealtimeEvent] when the vehicle begins
/// driving while charging was active. Returns `null` if no transition applies.
ChargingOverview? reconcileDrivingTransition({
  required RealtimeEvent event,
  required ChargingOverview? previous,
}) {
  if (event.rawData == null || previous == null) return null;
  final status = event.asVehicleStatus();
  if (status == null || status.vehicleState != VehicleState.driving) {
    return null;
  }

  final wasActiveOrConnected =
      previous.state == ChargingState.charging ||
      previous.state == ChargingState.paused ||
      previous.state == ChargingState.connected;
  if (!wasActiveOrConnected) return null;

  return previous.copyWith(
    state: ChargingState.notConnected,
    powerKw: null,
    sessionDurationSeconds: null,
    currentSessionId: null,
  );
}
