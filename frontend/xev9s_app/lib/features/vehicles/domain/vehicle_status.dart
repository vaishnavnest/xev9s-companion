import 'package:equatable/equatable.dart';

import '../../../core/constants/app_constants.dart';
import 'vehicle_status_enums.dart';
import 'vehicle_status_parser.dart';
import 'vehicle_status_summaries.dart';

export 'vehicle_connectivity.dart';
export 'vehicle_status_enums.dart';
export 'vehicle_status_summaries.dart';

const _statusSentinel = Object();

/// Primary Dashboard status representing the full physical and connected state of a vehicle.
class VehicleStatus extends Equatable {
  const VehicleStatus({
    required this.vehicleId,
    this.name,
    this.model,
    required this.vehicleState,
    required this.connectivity,
    this.battery,
    this.range,
    this.odometerKm,
    this.speedKmh,
    this.lockState,
    this.preconditioningState,
    this.charging,
    required this.lastUpdatedAt,
    this.isStale = false,
  });

  final String vehicleId;
  final String? name;
  final String? model;
  final VehicleState vehicleState;
  final ConnectivityStatus connectivity;
  final BatterySummary? battery;
  final RangeSummary? range;
  final double? odometerKm;
  final double? speedKmh;
  final LockState? lockState;
  final PreconditioningState? preconditioningState;
  final ChargingSummary? charging;
  final DateTime lastUpdatedAt;
  final bool isStale;

  /// Whether the vehicle is offline (connectivity offline OR vehicleState offline).
  bool get isOffline =>
      connectivity == ConnectivityStatus.offline ||
      vehicleState == VehicleState.offline;

  /// Whether stale data banner should be displayed.
  bool get showStale => isStale || isOffline;

  /// Evaluates effective battery severity level (server provided or derived from percentage).
  BatteryLevel get effectiveBatteryLevel => effectiveBatteryLevelForThreshold(
    AppConstants.lowBatteryThresholdDefault,
  );

  /// Evaluates effective battery severity level using [thresholdPercent] when
  /// the server does not provide [BatteryStatus.level]. Server-provided level still wins.
  BatteryLevel effectiveBatteryLevelForThreshold(int thresholdPercent) {
    final serverLevel = battery?.level;
    if (serverLevel != null && serverLevel != BatteryLevel.unknown) {
      return serverLevel;
    }
    final pct = battery?.percent;
    if (pct == null) return BatteryLevel.unavailable;
    if (pct <= thresholdPercent) return BatteryLevel.warning;
    return BatteryLevel.normal;
  }

  factory VehicleStatus.fromJson(Map<String, dynamic> json) =>
      parseVehicleStatusFromJson(json);

  Map<String, dynamic> toJson() => {
    'vehicleId': vehicleId,
    if (name != null) 'name': name,
    if (model != null) 'model': model,
    'vehicleState': vehicleState.wireValue,
    'connectivity': connectivity.wireValue,
    if (battery != null) 'battery': battery!.toJson(),
    if (range != null) 'range': range!.toJson(),
    if (odometerKm != null) 'odometerKm': odometerKm,
    if (speedKmh != null) 'speedKmh': speedKmh,
    if (lockState != null) 'lockState': lockState!.wireValue,
    if (preconditioningState != null)
      'preconditioningState': preconditioningState!.wireValue,
    if (charging != null) 'charging': charging!.toJson(),
    'lastUpdatedAt': lastUpdatedAt.toUtc().toIso8601String(),
    'isStale': isStale,
  };

  VehicleStatus copyWith({
    String? vehicleId,
    String? name,
    String? model,
    VehicleState? vehicleState,
    ConnectivityStatus? connectivity,
    Object? battery = _statusSentinel,
    Object? range = _statusSentinel,
    Object? odometerKm = _statusSentinel,
    Object? speedKmh = _statusSentinel,
    Object? lockState = _statusSentinel,
    Object? preconditioningState = _statusSentinel,
    Object? charging = _statusSentinel,
    DateTime? lastUpdatedAt,
    bool? isStale,
  }) {
    return VehicleStatus(
      vehicleId: vehicleId ?? this.vehicleId,
      name: name ?? this.name,
      model: model ?? this.model,
      vehicleState: vehicleState ?? this.vehicleState,
      connectivity: connectivity ?? this.connectivity,
      battery: identical(battery, _statusSentinel)
          ? this.battery
          : battery as BatterySummary?,
      range: identical(range, _statusSentinel)
          ? this.range
          : range as RangeSummary?,
      odometerKm: identical(odometerKm, _statusSentinel)
          ? this.odometerKm
          : odometerKm as double?,
      speedKmh: identical(speedKmh, _statusSentinel)
          ? this.speedKmh
          : speedKmh as double?,
      lockState: identical(lockState, _statusSentinel)
          ? this.lockState
          : lockState as LockState?,
      preconditioningState: identical(preconditioningState, _statusSentinel)
          ? this.preconditioningState
          : preconditioningState as PreconditioningState?,
      charging: identical(charging, _statusSentinel)
          ? this.charging
          : charging as ChargingSummary?,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      isStale: isStale ?? this.isStale,
    );
  }

  /// Merges a newer status into this status.
  /// If [newer] timestamp is older than [lastUpdatedAt], the update is ignored.
  VehicleStatus merge(VehicleStatus newer) {
    if (newer.lastUpdatedAt.isBefore(lastUpdatedAt)) {
      return this;
    }
    return newer.copyWith(
      name: newer.name ?? name,
      model: newer.model ?? model,
      connectivity: newer.connectivity == ConnectivityStatus.unknown
          ? connectivity
          : newer.connectivity,
    );
  }

  @override
  List<Object?> get props => [
    vehicleId,
    name,
    model,
    vehicleState,
    connectivity,
    battery,
    range,
    odometerKm,
    speedKmh,
    lockState,
    preconditioningState,
    charging,
    lastUpdatedAt,
    isStale,
  ];
}
