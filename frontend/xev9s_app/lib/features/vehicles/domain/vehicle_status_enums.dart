import 'vehicle_connectivity.dart';

export 'vehicle_connectivity.dart';

typedef ConnectivityStatus = VehicleConnectivity;

/// Operational motion/power state of the vehicle.
enum VehicleState {
  parked('PARKED'),
  driving('DRIVING'),
  charging('CHARGING'),
  offline('OFFLINE'),
  unknown('UNKNOWN');

  const VehicleState(this.wireValue);
  final String wireValue;

  static VehicleState fromString(String? value) {
    if (value == null || value.trim().isEmpty) return VehicleState.unknown;
    final normalized = value.trim().toUpperCase();
    for (final state in VehicleState.values) {
      if (state.wireValue == normalized) return state;
    }
    return VehicleState.unknown;
  }
}

/// Central physical lock status of vehicle doors and closures.
enum LockState {
  locked('LOCKED'),
  unlocked('UNLOCKED'),
  unknown('UNKNOWN');

  const LockState(this.wireValue);
  final String wireValue;

  static LockState fromString(String? value) {
    if (value == null || value.trim().isEmpty) return LockState.unknown;
    final normalized = value.trim().toUpperCase();
    for (final state in LockState.values) {
      if (state.wireValue == normalized) return state;
    }
    return LockState.unknown;
  }
}

/// Remote HVAC climate pre-conditioning status.
enum PreconditioningState {
  active('ACTIVE'),
  inactive('INACTIVE'),
  unknown('UNKNOWN');

  const PreconditioningState(this.wireValue);
  final String wireValue;

  static PreconditioningState fromString(String? value) {
    if (value == null || value.trim().isEmpty) {
      return PreconditioningState.unknown;
    }
    final normalized = value.trim().toUpperCase();
    for (final state in PreconditioningState.values) {
      if (state.wireValue == normalized) return state;
    }
    return PreconditioningState.unknown;
  }
}

/// EV high-voltage battery charging status.
enum ChargingState {
  notConnected('NOT_CONNECTED'),
  connected('CONNECTED'),
  charging('CHARGING'),
  paused('PAUSED'),
  completed('COMPLETED'),
  interrupted('INTERRUPTED'),
  unknown('UNKNOWN');

  const ChargingState(this.wireValue);
  final String wireValue;

  static ChargingState fromString(String? value) {
    if (value == null || value.trim().isEmpty) return ChargingState.unknown;
    final normalized = value.trim().toUpperCase();
    if (normalized == 'DISCONNECTED') return ChargingState.notConnected;
    if (normalized == 'ACTIVE') return ChargingState.charging;
    for (final state in ChargingState.values) {
      if (state.wireValue == normalized) return state;
    }
    return ChargingState.unknown;
  }
}

/// Battery state severity classification.
enum BatteryLevel {
  normal('NORMAL'),
  warning('WARNING'),
  unavailable('UNAVAILABLE'),
  unknown('UNKNOWN');

  const BatteryLevel(this.wireValue);
  final String wireValue;

  static BatteryLevel fromString(String? value) {
    if (value == null || value.trim().isEmpty) return BatteryLevel.unknown;
    final normalized = value.trim().toUpperCase();
    for (final level in BatteryLevel.values) {
      if (level.wireValue == normalized) return level;
    }
    return BatteryLevel.unknown;
  }
}
