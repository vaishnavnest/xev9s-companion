import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/realtime_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/application/vehicle_status_provider.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/location_repository.dart';
import '../domain/vehicle_location.dart';
import 'vehicle_location_event_helper.dart';

/// AsyncNotifier managing the live and last-known position of the active vehicle.
class VehicleLocationNotifier extends AsyncNotifier<VehicleLocation?> {
  LocationRepository? _repository;
  Object? _refreshError;
  String? _currentVehicleId;
  VehicleLocation? _lastGeocodedLocation;
  DateTime? _lastAddressFetchAt;
  bool _isFetchingAddress = false;

  static const double _addressRefreshDistanceMeters = 150.0;
  static const Duration _addressRefreshCooldown = Duration(seconds: 10);

  /// Exposes the last background refresh error while preserving existing location data.
  Object? get lastRefreshError => _refreshError;

  @override
  FutureOr<VehicleLocation?> build() async {
    _repository = ref.watch(locationRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    _currentVehicleId = vehicleId;
    _lastGeocodedLocation = null;
    _lastAddressFetchAt = null;
    _refreshError = null;

    if (vehicleId == null || vehicleId.isEmpty) {
      return null;
    }

    ref.listen(authControllerProvider, (previous, next) {
      if (next is AuthUnauthenticated) {
        _lastGeocodedLocation = null;
        _lastAddressFetchAt = null;
        _refreshError = null;
        state = const AsyncData(null);
      }
    });

    ref.listen(realtimeEventsProvider, (previous, next) {
      next.whenData((event) {
        if (event.vehicleId != _currentVehicleId) return;
        _handleRealtimeEvent(event);
      });
    });

    ref.listen(realtimeResyncProvider, (previous, next) {
      next.whenData((_) => refresh());
    });

    ref.listen(vehicleStatusProvider, (previous, next) {
      final prevStatus = previous?.asData?.value;
      final nextStatus = next.asData?.value;
      if (nextStatus == null || nextStatus.vehicleId != _currentVehicleId) {
        return;
      }

      if (nextStatus.isOffline) {
        final current = state.hasValue ? state.value : null;
        if (current != null && current.isCurrent) {
          state = AsyncData(current.copyWith(isCurrent: false));
        }
      } else if (prevStatus != null &&
          prevStatus.isOffline &&
          !nextStatus.isOffline) {
        refresh();
      }
    });

    final initial = _applyOfflineStatus(
      await _repository!.getLocation(vehicleId),
    );
    if (initial.hasCoordinates) _lastGeocodedLocation = initial;
    return initial;
  }

  VehicleLocation _applyOfflineStatus(VehicleLocation location) {
    final status = ref.read(vehicleStatusProvider).asData?.value;
    if (status != null &&
        status.vehicleId == location.vehicleId &&
        status.isOffline &&
        location.isCurrent) {
      return location.copyWith(isCurrent: false);
    }
    return location;
  }

  /// Refreshes vehicle location via REST while keeping previous data visible (no spinner flash).
  Future<void> refresh() async {
    final vehicleId = _currentVehicleId;
    if (vehicleId == null || vehicleId.isEmpty) return;

    // Preserve current data while loading to avoid flashing spinner
    // ignore: invalid_use_of_internal_member
    state = const AsyncLoading<VehicleLocation?>().copyWithPrevious(state);

    try {
      final location = _applyOfflineStatus(
        await _repository!.getLocation(vehicleId),
      );
      if (location.hasCoordinates) _lastGeocodedLocation = location;
      _refreshError = null;
      state = AsyncData(location);
    } catch (e, st) {
      _refreshError = e;
      if (state.hasValue && state.value != null) {
        state = AsyncData(state.value);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    var incoming = parseLocationRealtimeEvent(event);
    if (incoming == null) return;
    incoming = _applyOfflineStatus(incoming);

    final current = state.hasValue ? state.value : null;
    if (current == null) {
      if (incoming.description != null && incoming.hasCoordinates) {
        _lastGeocodedLocation = incoming;
      }
      state = AsyncData(incoming);
      if (incoming.description == null && incoming.hasCoordinates) {
        _scheduleAddressFetch(incoming.vehicleId);
      }
      return;
    }

    final currentReported = current.reportedAt;
    final newReported = incoming.reportedAt;
    if (currentReported == null ||
        (newReported != null && newReported.isAfter(currentReported))) {
      final hadDescription = incoming.description != null;
      final anchor = _lastGeocodedLocation ?? current;
      final movedEnough = hasMovedBeyondAddressThreshold(
        anchor,
        incoming,
        _addressRefreshDistanceMeters,
      );
      if (hadDescription && incoming.hasCoordinates) {
        _lastGeocodedLocation = incoming;
      } else if (!hadDescription && current.description != null) {
        incoming = incoming.copyWith(description: current.description);
      }
      state = AsyncData(incoming);

      if (!hadDescription &&
          (incoming.description == null || movedEnough) &&
          incoming.hasCoordinates) {
        _scheduleAddressFetch(incoming.vehicleId);
      }
    }
  }

  void _scheduleAddressFetch(String vehicleId) {
    if (_isFetchingAddress || _repository == null) return;
    final now = DateTime.now();
    if (_lastAddressFetchAt != null &&
        now.difference(_lastAddressFetchAt!) < _addressRefreshCooldown) {
      return;
    }

    _isFetchingAddress = true;
    _lastAddressFetchAt = now;

    unawaited(() async {
      try {
        final fetched = await _repository!.getLocation(vehicleId);
        if (!ref.mounted || _currentVehicleId != vehicleId) return;
        final latest = state.hasValue ? state.value : null;
        if (latest == null) {
          if (fetched.hasCoordinates) _lastGeocodedLocation = fetched;
          state = AsyncData(fetched);
        } else if (fetched.description != null &&
            fetched.description!.trim().isNotEmpty) {
          if (fetched.hasCoordinates) _lastGeocodedLocation = fetched;
          state = AsyncData(latest.copyWith(description: fetched.description));
        }
      } catch (_) {
        // Silent background address fetch failure is safely ignored
      } finally {
        _isFetchingAddress = false;
      }
    }());
  }
}

/// Provider exposing live/last-known [VehicleLocation] for the currently active vehicle.
/// Automatically resets/reloads when the selected vehicle changes or on logout.
final vehicleLocationProvider =
    AsyncNotifierProvider<VehicleLocationNotifier, VehicleLocation?>(
      VehicleLocationNotifier.new,
    );

/// Exposes the last REST refresh error for location if any occurred while data was retained.
final vehicleLocationRefreshErrorProvider = Provider<Object?>((ref) {
  ref.watch(vehicleLocationProvider);
  final notifier = ref.watch(vehicleLocationProvider.notifier);
  return notifier.lastRefreshError;
});
