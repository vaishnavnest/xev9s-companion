import 'package:latlong2/latlong.dart';

import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/domain/vehicle_status.dart';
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
      if (!map.containsKey('is_current')) {
        map['is_current'] = true;
      }
      if (!map.containsKey('timestamp')) {
        map['timestamp'] = event.timestamp.toUtc().toIso8601String();
      }
    }

    if (!map.containsKey('vehicle_id') || map['vehicle_id'] == null) {
      map['vehicle_id'] = event.vehicleId;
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

/// Forces `isCurrent` to `false` when the vehicle status is already offline.
VehicleLocation resolveLocationWithOfflineStatus(
  VehicleLocation location,
  VehicleStatus? status,
) {
  if (status != null &&
      status.vehicleId == location.vehicleId &&
      status.isOffline &&
      location.isCurrent) {
    return location.copyWith(isCurrent: false);
  }
  return location;
}

/// Result of merging an incoming realtime [VehicleLocation] into existing state.
class LocationMergeResult {
  const LocationMergeResult({
    required this.nextLocation,
    required this.lastGeocoded,
    required this.shouldFetchAddress,
  });

  final VehicleLocation nextLocation;
  final VehicleLocation? lastGeocoded;
  final bool shouldFetchAddress;
}

/// Merges a realtime [incoming] location with [current] and [lastGeocoded],
/// returning `null` if [incoming] is older than [current].
LocationMergeResult? mergeRealtimeLocation({
  required VehicleLocation incoming,
  required VehicleLocation? current,
  required VehicleLocation? lastGeocoded,
  required double addressRefreshDistanceMeters,
}) {
  if (current == null) {
    final geocoded = (incoming.description != null && incoming.hasCoordinates)
        ? incoming
        : lastGeocoded;
    return LocationMergeResult(
      nextLocation: incoming,
      lastGeocoded: geocoded,
      shouldFetchAddress:
          incoming.description == null && incoming.hasCoordinates,
    );
  }

  final currentReported = current.reportedAt;
  final newReported = incoming.reportedAt;
  if (currentReported != null &&
      (newReported == null || !newReported.isAfter(currentReported))) {
    return null;
  }

  final hadDescription = incoming.description != null;
  final anchor = lastGeocoded ?? current;
  final movedEnough = hasMovedBeyondAddressThreshold(
    anchor,
    incoming,
    addressRefreshDistanceMeters,
  );

  var next = incoming;
  var nextGeocoded = lastGeocoded;
  if (hadDescription && incoming.hasCoordinates) {
    nextGeocoded = incoming;
  } else if (!hadDescription && current.description != null) {
    next = incoming.copyWith(description: current.description);
  }

  final shouldFetch =
      !hadDescription &&
      (next.description == null || movedEnough) &&
      next.hasCoordinates;

  return LocationMergeResult(
    nextLocation: next,
    lastGeocoded: nextGeocoded,
    shouldFetchAddress: shouldFetch,
  );
}
