import 'package:latlong2/latlong.dart';

import '../../vehicles/domain/realtime_event.dart';
import '../domain/vehicle_location.dart';

/// Parses a `vehicle.location` or `vehicle.status` [RealtimeEvent] into a
/// [VehicleLocation], or returns `null` if the event is irrelevant or invalid.
VehicleLocation? parseLocationRealtimeEvent(RealtimeEvent event) {
  if (event.type != RealtimeEventType.vehicleLocation &&
      event.type != RealtimeEventType.vehicleStatus) {
    return null;
  }
  if (event.rawData == null) return null;

  try {
    final map = Map<String, dynamic>.from(event.rawData!);
    if (event.type == RealtimeEventType.vehicleStatus) {
      if (map['latitude'] is! num || map['longitude'] is! num) {
        return null;
      }
      if (!map.containsKey('isCurrent') && !map.containsKey('is_current')) {
        map['isCurrent'] = true;
      }
      if (!map.containsKey('reportedAt') && !map.containsKey('timestamp')) {
        map['reportedAt'] = event.timestamp.toUtc().toIso8601String();
      }
    }

    if (!map.containsKey('vehicleId') || map['vehicleId'] == null) {
      map['vehicleId'] = event.vehicleId;
    }

    final incoming = VehicleLocation.fromJson(map);
    if (event.type == RealtimeEventType.vehicleStatus &&
        !incoming.hasCoordinates) {
      return null;
    }
    return incoming;
  } catch (_) {
    // Parse failures in push events are safely ignored, not thrown
    return null;
  }
}

/// Returns true if the vehicle moved at least [thresholdMeters] between locations.
bool hasMovedBeyondAddressThreshold(
  VehicleLocation previous,
  VehicleLocation next,
  double thresholdMeters,
) {
  if (!previous.hasCoordinates || !next.hasCoordinates) return true;
  final meters = const Distance().as(
    LengthUnit.Meter,
    LatLng(previous.latitude!, previous.longitude!),
    LatLng(next.latitude!, next.longitude!),
  );
  return meters >= thresholdMeters;
}
