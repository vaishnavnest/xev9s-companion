import 'package:equatable/equatable.dart';

import 'vehicle_status_enums.dart';

/// High-voltage battery telemetry snapshot.
class BatterySummary extends Equatable {
  const BatterySummary({this.percent, this.level});

  final double? percent;
  final BatteryLevel? level;

  factory BatterySummary.fromJson(Map<String, dynamic> json) {
    return BatterySummary(
      percent: (json['percent'] as num?)?.toDouble(),
      level: json['level'] != null
          ? BatteryLevel.fromString(json['level'] as String?)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    if (percent != null) 'percent': percent,
    if (level != null) 'level': level!.wireValue,
  };

  BatterySummary copyWith({double? percent, BatteryLevel? level}) {
    return BatterySummary(
      percent: percent ?? this.percent,
      level: level ?? this.level,
    );
  }

  @override
  List<Object?> get props => [percent, level];
}

/// Estimated remaining driving range.
class RangeSummary extends Equatable {
  const RangeSummary({this.estimatedKm});

  final double? estimatedKm;

  factory RangeSummary.fromJson(Map<String, dynamic> json) {
    return RangeSummary(estimatedKm: (json['estimatedKm'] as num?)?.toDouble());
  }

  Map<String, dynamic> toJson() => {
    if (estimatedKm != null) 'estimatedKm': estimatedKm,
  };

  RangeSummary copyWith({double? estimatedKm}) {
    return RangeSummary(estimatedKm: estimatedKm ?? this.estimatedKm);
  }

  @override
  List<Object?> get props => [estimatedKm];
}

/// High-voltage charging session snapshot.
class ChargingSummary extends Equatable {
  const ChargingSummary({this.state = ChargingState.unknown, this.powerKw});

  final ChargingState state;
  final double? powerKw;

  factory ChargingSummary.fromJson(Map<String, dynamic> json) {
    return ChargingSummary(
      state: json['state'] != null
          ? ChargingState.fromString(json['state'] as String?)
          : ChargingState.unknown,
      powerKw: (json['powerKw'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'state': state.wireValue,
    if (powerKw != null) 'powerKw': powerKw,
  };

  ChargingSummary copyWith({ChargingState? state, double? powerKw}) {
    return ChargingSummary(
      state: state ?? this.state,
      powerKw: powerKw ?? this.powerKw,
    );
  }

  @override
  List<Object?> get props => [state, powerKw];
}
