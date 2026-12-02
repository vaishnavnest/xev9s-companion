import 'package:equatable/equatable.dart';

import 'vehicle_status.dart';

/// Lightweight snapshot of a charging.updated event payload.
class ChargingOverviewLite extends Equatable {
  const ChargingOverviewLite({
    this.state = ChargingState.unknown,
    this.powerKw,
    this.batteryPercent,
  });

  final ChargingState state;
  final double? powerKw;
  final double? batteryPercent;

  factory ChargingOverviewLite.fromJson(Map<String, dynamic> json) {
    final eventMap = json['event'] is Map<String, dynamic>
        ? json['event'] as Map<String, dynamic>
        : null;
    final sessionMap = json['session'] is Map<String, dynamic>
        ? json['session'] as Map<String, dynamic>
        : null;

    final rawState =
        (json['state'] ??
                sessionMap?['status'] ??
                eventMap?['event_type'] ??
                json['charging_status'])
            as String?;
    final power =
        (json['powerKw'] ??
                json['charging_power_kw'] ??
                eventMap?['charging_power_kw'] ??
                sessionMap?['charging_power_kw'])
            as num?;
    final battery =
        (json['batteryPercent'] ??
                json['battery_percentage'] ??
                eventMap?['battery_percentage'] ??
                sessionMap?['ending_battery_percentage'] ??
                sessionMap?['starting_battery_percentage'])
            as num?;

    return ChargingOverviewLite(
      state: rawState != null
          ? ChargingState.fromString(rawState)
          : ChargingState.unknown,
      powerKw: power?.toDouble(),
      batteryPercent: battery?.toDouble(),
    );
  }

  @override
  List<Object?> get props => [state, powerKw, batteryPercent];
}

/// Lightweight snapshot of a connectivity.changed event payload.
class ConnectivityStatusLite extends Equatable {
  const ConnectivityStatusLite({
    this.status = ConnectivityStatus.unknown,
    this.lastCommunicationAt,
  });

  final ConnectivityStatus status;
  final DateTime? lastCommunicationAt;

  factory ConnectivityStatusLite.fromJson(Map<String, dynamic> json) {
    DateTime? lastComm;
    final rawTime = json['lastCommunicationAt'] as String?;
    if (rawTime != null) {
      lastComm = DateTime.tryParse(rawTime);
    }

    return ConnectivityStatusLite(
      status: json['status'] != null
          ? ConnectivityStatus.fromString(json['status'] as String?)
          : ConnectivityStatus.unknown,
      lastCommunicationAt: lastComm,
    );
  }

  @override
  List<Object?> get props => [status, lastCommunicationAt];
}
