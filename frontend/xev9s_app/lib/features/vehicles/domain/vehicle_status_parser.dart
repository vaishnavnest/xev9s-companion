import 'vehicle_status.dart';

/// Parses a [VehicleStatus] from backend snake_case telemetry payloads.
VehicleStatus parseVehicleStatusFromJson(Map<String, dynamic> json) {
  final vehicleId = json['vehicle_id'] as String?;
  if (vehicleId == null || vehicleId.trim().isEmpty) {
    throw const FormatException('Missing required field: vehicle_id');
  }

  final rawVehicleState = json['operating_state'] as String?;
  if (rawVehicleState == null) {
    throw const FormatException('Missing required field: operating_state');
  }
  final vehicleState = VehicleState.fromString(rawVehicleState);

  final rawConnectivity =
      (json['connectivity_status'] ?? 'UNKNOWN') as String?;
  final connectivity = ConnectivityStatus.fromString(rawConnectivity);

  final rawLastUpdatedAt = (json['timestamp'] ?? json['received_at']) as String?;
  if (rawLastUpdatedAt == null) {
    throw const FormatException('Missing required field: timestamp');
  }
  final lastUpdatedAt = DateTime.tryParse(rawLastUpdatedAt);
  if (lastUpdatedAt == null) {
    throw FormatException(
      'Invalid ISO-8601 date for timestamp: $rawLastUpdatedAt',
    );
  }

  BatterySummary? battery;
  if (json['battery_percentage'] != null) {
    final pct = (json['battery_percentage'] as num?)?.toDouble();
    battery = BatterySummary(percent: pct);
  }

  RangeSummary? range;
  if (json['estimated_range_km'] != null) {
    final rkm = (json['estimated_range_km'] as num?)?.toDouble();
    range = RangeSummary(estimatedKm: rkm);
  }

  final odometerKm = (json['odometer_km'] as num?)?.toDouble();
  final speedKmh = (json['speed_kph'] as num?)?.toDouble();

  LockState? lockState;
  if (json['is_locked'] != null) {
    lockState = json['is_locked'] == true
        ? LockState.locked
        : LockState.unlocked;
  }

  PreconditioningState? preconditioningState;
  if (json['cabin_preconditioning_active'] != null) {
    preconditioningState = json['cabin_preconditioning_active'] == true
        ? PreconditioningState.active
        : PreconditioningState.inactive;
  }

  ChargingSummary? charging;
  if (json['charging_status'] != null || json['charging_power_kw'] != null) {
    final cState = ChargingState.fromString(json['charging_status'] as String?);
    final pKw = (json['charging_power_kw'] as num?)?.toDouble();
    charging = ChargingSummary(state: cState, powerKw: pKw);
  }

  return VehicleStatus(
    vehicleId: vehicleId,
    vehicleState: vehicleState,
    connectivity: connectivity,
    battery: battery,
    range: range,
    odometerKm: odometerKm,
    speedKmh: speedKmh,
    lockState: lockState,
    preconditioningState: preconditioningState,
    charging: charging,
    lastUpdatedAt: lastUpdatedAt,
    isStale: json['is_stale'] as bool? ?? false,
  );
}
