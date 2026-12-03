import 'vehicle_status.dart';

/// Parses a [VehicleStatus] from either camelCase REST/cache payloads or
/// snake_case realtime telemetry payloads.
VehicleStatus parseVehicleStatusFromJson(Map<String, dynamic> json) {
  final vehicleId = (json['vehicleId'] ?? json['vehicle_id']) as String?;
  if (vehicleId == null || vehicleId.trim().isEmpty) {
    throw const FormatException('Missing required field: vehicleId');
  }

  final rawVehicleState =
      (json['vehicleState'] ?? json['operating_state']) as String?;
  if (rawVehicleState == null) {
    throw const FormatException('Missing required field: vehicleState');
  }
  final vehicleState = VehicleState.fromString(rawVehicleState);

  final rawConnectivity =
      (json['connectivity'] ??
              json['connectivity_status'] ??
              (json.containsKey('operating_state') ? 'UNKNOWN' : null))
          as String?;
  if (rawConnectivity == null) {
    throw const FormatException('Missing required field: connectivity');
  }
  final connectivity = ConnectivityStatus.fromString(rawConnectivity);

  final rawLastUpdatedAt =
      (json['lastUpdatedAt'] ?? json['timestamp'] ?? json['received_at'])
          as String?;
  if (rawLastUpdatedAt == null) {
    throw const FormatException('Missing required field: lastUpdatedAt');
  }
  final lastUpdatedAt = DateTime.tryParse(rawLastUpdatedAt);
  if (lastUpdatedAt == null) {
    throw FormatException(
      'Invalid ISO-8601 date for lastUpdatedAt: $rawLastUpdatedAt',
    );
  }

  BatterySummary? battery;
  if (json['battery'] != null) {
    battery = BatterySummary.fromJson(json['battery'] as Map<String, dynamic>);
  } else if (json['battery_percentage'] != null ||
      json['batteryPercent'] != null) {
    final pct = (json['battery_percentage'] ?? json['batteryPercent'] as num?)
        ?.toDouble();
    battery = BatterySummary(percent: pct);
  }

  RangeSummary? range;
  if (json['range'] != null) {
    range = RangeSummary.fromJson(json['range'] as Map<String, dynamic>);
  } else if (json['estimated_range_km'] != null || json['rangeKm'] != null) {
    final rkm = (json['estimated_range_km'] ?? json['rangeKm'] as num?)
        ?.toDouble();
    range = RangeSummary(estimatedKm: rkm);
  }

  final odometerKm = (json['odometerKm'] ?? json['odometer_km'] as num?)
      ?.toDouble();
  final speedKmh =
      (json['speedKmh'] ?? json['speed_kph'] ?? json['speed'] as num?)
          ?.toDouble();

  LockState? lockState;
  if (json['lockState'] != null) {
    lockState = LockState.fromString(json['lockState'] as String?);
  } else if (json['is_locked'] != null) {
    lockState = json['is_locked'] == true
        ? LockState.locked
        : LockState.unlocked;
  }

  PreconditioningState? preconditioningState;
  if (json['preconditioningState'] != null) {
    preconditioningState = PreconditioningState.fromString(
      json['preconditioningState'] as String?,
    );
  } else if (json['cabin_preconditioning_active'] != null) {
    preconditioningState = json['cabin_preconditioning_active'] == true
        ? PreconditioningState.active
        : PreconditioningState.inactive;
  }

  ChargingSummary? charging;
  if (json['charging'] != null) {
    charging = ChargingSummary.fromJson(
      json['charging'] as Map<String, dynamic>,
    );
  } else if (json['charging_status'] != null ||
      json['chargingState'] != null ||
      json['charging_power_kw'] != null) {
    final cState = ChargingState.fromString(
      json['charging_status'] as String? ?? json['chargingState'] as String?,
    );
    final pKw = (json['charging_power_kw'] ?? json['powerKw'] as num?)
        ?.toDouble();
    charging = ChargingSummary(state: cState, powerKw: pKw);
  }

  return VehicleStatus(
    vehicleId: vehicleId,
    name: json['name'] as String?,
    model: json['model'] as String?,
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
    isStale: (json['isStale'] ?? json['is_stale']) as bool? ?? false,
  );
}
