import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/realtime/realtime_providers.dart';
import '../../../vehicles/domain/realtime_event.dart';
import '../../../vehicles/selected_vehicle_provider.dart';
import '../../data/charging_repository.dart';
import '../../domain/charging_overview.dart';
import '../../domain/charging_schedule.dart';
import 'charging_overview_realtime_helper.dart';
import 'charging_sessions_provider.dart';

/// Notifier tracking the timestamp of the last applied [ChargingOverview] update.
class ChargingOverviewLastUpdatedNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void setTimestamp(DateTime? time) => state = time;
}

final chargingOverviewLastUpdatedProvider =
    NotifierProvider<ChargingOverviewLastUpdatedNotifier, DateTime?>(
      ChargingOverviewLastUpdatedNotifier.new,
    );

/// Notifier tracking in-flight action state (loading/error) for form operations.
class ChargingActionStateNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  void setLoading() => state = const AsyncLoading();
  void setData() => state = const AsyncData(null);
  void setError(Object e, StackTrace st) => state = AsyncError(e, st);
}

final chargingActionStateProvider =
    NotifierProvider<ChargingActionStateNotifier, AsyncValue<void>>(
      ChargingActionStateNotifier.new,
    );

/// AsyncNotifier managing live charging overview for the active vehicle.
class ChargingOverviewNotifier extends AsyncNotifier<ChargingOverview?> {
  ChargingRepository? _repository;
  String? _currentVehicleId;

  @override
  FutureOr<ChargingOverview?> build() async {
    _repository = ref.watch(chargingRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    _currentVehicleId = vehicleId;

    if (vehicleId == null || vehicleId.isEmpty) {
      ref.read(chargingOverviewLastUpdatedProvider.notifier).setTimestamp(null);
      return null;
    }

    ref.listen(realtimeEventsProvider, (_, next) {
      next.whenData((event) {
        final activeId = _currentVehicleId ?? ref.read(selectedVehicleProvider);
        if (event.vehicleId == activeId) _handleRealtimeEvent(event);
      });
    });

    ref.listen(realtimeResyncProvider, (_, next) {
      next.whenData((_) => refresh());
    });

    final overview = await _repository!.getOverview(vehicleId);
    ref
        .read(chargingOverviewLastUpdatedProvider.notifier)
        .setTimestamp(DateTime.now());
    return overview;
  }

  /// Refreshes overview via REST while preserving previous data to prevent spinner flash.
  Future<void> refresh() async {
    final vehicleId = _currentVehicleId;
    if (vehicleId == null || vehicleId.isEmpty) return;

    // ignore: invalid_use_of_internal_member
    state = const AsyncLoading<ChargingOverview?>().copyWithPrevious(state);

    try {
      final overview = await _repository!.getOverview(vehicleId);
      ref
          .read(chargingOverviewLastUpdatedProvider.notifier)
          .setTimestamp(DateTime.now());
      state = AsyncData(overview);
    } catch (e, st) {
      if (state.hasValue && state.value != null) {
        state = AsyncData(state.value);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  Future<ChargingOverview> _runAction(
    Future<ChargingOverview> Function(String vehicleId) action,
  ) async {
    final vehicleId = _currentVehicleId;
    if (vehicleId == null || vehicleId.isEmpty) {
      throw StateError('No vehicle selected');
    }

    final actionNotifier = ref.read(chargingActionStateProvider.notifier);
    actionNotifier.setLoading();
    try {
      final updated = await action(vehicleId);
      ref
          .read(chargingOverviewLastUpdatedProvider.notifier)
          .setTimestamp(DateTime.now());
      state = AsyncData(updated);
      actionNotifier.setData();
      return updated;
    } catch (e, st) {
      actionNotifier.setError(e, st);
      rethrow;
    }
  }

  /// Sets charging target percent without optimistic UI update; updates on server response.
  Future<ChargingOverview> setTarget(int targetPercent) =>
      _runAction((id) => _repository!.setTarget(id, targetPercent));

  /// Saves or updates the charging schedule without optimistic UI update.
  Future<ChargingOverview> saveSchedule(ChargingSchedule schedule) =>
      _runAction((id) => _repository!.saveSchedule(id, schedule));

  /// Deletes the charging schedule.
  Future<ChargingOverview> deleteSchedule() =>
      _runAction((id) => _repository!.deleteSchedule(id));

  void _handleRealtimeEvent(RealtimeEvent event) {
    final previous = state.hasValue ? state.value : null;
    if (event.type == RealtimeEventType.chargingUpdated) {
      try {
        final merged = mergeRealtimeChargingOverview(
          event: event,
          previous: previous,
          lastUpdated: ref.read(chargingOverviewLastUpdatedProvider),
        );
        if (merged == null) return;
        if (merged.invalidateSessions) ref.invalidate(chargingSessionsProvider);
        ref
            .read(chargingOverviewLastUpdatedProvider.notifier)
            .setTimestamp(event.timestamp);
        state = AsyncData(merged.overview);
      } catch (_) {}
    } else if (event.type == RealtimeEventType.vehicleStatus) {
      try {
        final transitioned = reconcileDrivingTransition(
          event: event,
          previous: previous,
        );
        if (transitioned == null) return;
        ref.invalidate(chargingSessionsProvider);
        state = AsyncData(transitioned);
        ref
            .read(chargingOverviewLastUpdatedProvider.notifier)
            .setTimestamp(event.timestamp);
      } catch (_) {}
    }
  }
}

/// Provider for active vehicle's [ChargingOverview].
final chargingOverviewProvider =
    AsyncNotifierProvider<ChargingOverviewNotifier, ChargingOverview?>(
      ChargingOverviewNotifier.new,
    );
