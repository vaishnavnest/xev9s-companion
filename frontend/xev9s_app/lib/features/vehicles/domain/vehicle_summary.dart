import 'package:equatable/equatable.dart';

import 'association_status.dart';
import 'vehicle_connectivity.dart';

/// Summary representation of an associated or pending vehicle.
class VehicleSummary extends Equatable {
  const VehicleSummary({
    required this.vehicleId,
    required this.model,
    required this.identifier,
    required this.associationStatus,
    this.connectivity,
  });

  final String vehicleId;
  final String model;
  final String identifier;
  final AssociationStatus associationStatus;
  final VehicleConnectivity? connectivity;

  /// User-facing display name.
  String get displayName => model;

  bool get isAssociated => associationStatus == AssociationStatus.associated;
  bool get isPending => associationStatus == AssociationStatus.pending;
  bool get isOnline => connectivity == VehicleConnectivity.online;
  bool get isOffline => connectivity == VehicleConnectivity.offline;

  factory VehicleSummary.fromJson(Map<String, dynamic> json) {
    final vehicleId = json['vehicle_id'] as String?;
    final model = json['model'] as String?;
    final rawStatus = json['association_status'] as String?;
    final rawConnectivity = json['connectivity_status'] as String?;

    if (vehicleId == null || vehicleId.isEmpty) {
      throw const FormatException('Missing required field: vehicle_id');
    }
    if (model == null || model.isEmpty) {
      throw const FormatException('Missing required field: model');
    }
    if (rawStatus == null || rawStatus.isEmpty) {
      throw const FormatException('Missing required field: association_status');
    }

    return VehicleSummary(
      vehicleId: vehicleId,
      model: model,
      identifier: vehicleId,
      associationStatus: AssociationStatus.fromString(rawStatus),
      connectivity: rawConnectivity != null
          ? VehicleConnectivity.fromString(rawConnectivity)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'vehicle_id': vehicleId,
    'model': model,
    'association_status': associationStatus.wireValue,
    if (connectivity != null) 'connectivity_status': connectivity!.wireValue,
  };

  @override
  List<Object?> get props => [
    vehicleId,
    model,
    identifier,
    associationStatus,
    connectivity,
  ];
}
