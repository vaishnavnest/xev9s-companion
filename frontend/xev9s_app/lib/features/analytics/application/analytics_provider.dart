import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/validators.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/analytics_repository.dart';
import '../domain/analytics_summary.dart';

/// State held by [AnalyticsNotifier].
class AnalyticsState extends Equatable {
  const AnalyticsState({
    this.query = const AnalyticsQuery.preset(AnalyticsPeriodType.week),
    this.summary,
    this.refreshError,
  });

  final AnalyticsQuery query;
  final AnalyticsSummary? summary;

  /// Non-null when a subsequent refresh or period switch failed while
  /// preserving [summary] for display.
  final Object? refreshError;

  AnalyticsState copyWith({
    AnalyticsQuery? query,
    AnalyticsSummary? summary,
    Object? refreshError,
    bool clearRefreshError = false,
  }) {
    return AnalyticsState(
      query: query ?? this.query,
      summary: summary ?? this.summary,
      refreshError:
          clearRefreshError ? null : (refreshError ?? this.refreshError),
    );
  }

  @override
  List<Object?> get props => [query, summary, refreshError];
}

/// Manages Driving & Energy analytics state for the selected vehicle (UC-07).
///
/// Keeps the selected period alive across in-app navigation, resets on vehicle
/// change or logout, and discards out-of-order responses.
class AnalyticsNotifier extends AsyncNotifier<AnalyticsState> {
  AnalyticsRepository? _repository;
  String? _currentVehicleId;
  AnalyticsQuery _activeQuery =
      const AnalyticsQuery.preset(AnalyticsPeriodType.week);
  int _requestSequence = 0;

  @override
  FutureOr<AnalyticsState> build() async {
    _repository = ref.watch(analyticsRepositoryProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final authState = ref.watch(authControllerProvider);

    _currentVehicleId = vehicleId;
    _activeQuery = const AnalyticsQuery.preset(AnalyticsPeriodType.week);
    _requestSequence++;

    if (authState is! AuthAuthenticated ||
        vehicleId == null ||
        vehicleId.isEmpty) {
      return const AnalyticsState();
    }

    final seq = _requestSequence;
    final summary = await _repository!.getSummary(vehicleId, _activeQuery);
    if (seq != _requestSequence || _currentVehicleId != vehicleId) {
      return state.asData?.value ?? AnalyticsState(query: _activeQuery);
    }
    return AnalyticsState(query: _activeQuery, summary: summary);
  }

  /// Switches to a preset period (`day`, `week`, or `month`).
  Future<void> setPreset(AnalyticsPeriodType period) async {
    if (period == AnalyticsPeriodType.custom) return;
    await _loadForQuery(AnalyticsQuery.preset(period));
  }

  /// Validates and switches to a custom date range `[from, to]`.
  /// Returns a validation error message if invalid, or `null` if accepted.
  Future<String?> setCustomRange(DateTime from, DateTime to, {DateTime? now}) async {
    final validationError = Validators.dateRange(from, to, now: now);
    if (validationError != null) {
      return validationError;
    }
    await _loadForQuery(AnalyticsQuery.custom(from: from, to: to));
    return null;
  }

  /// Refreshes the currently selected query while keeping previous data visible.
  Future<void> refresh() async {
    await _loadForQuery(_activeQuery);
  }

  Future<void> _loadForQuery(AnalyticsQuery query) async {
    final vehicleId = _currentVehicleId;
    final repository = _repository;
    if (vehicleId == null || vehicleId.isEmpty || repository == null) {
      return;
    }

    _activeQuery = query;
    final seq = ++_requestSequence;
    final previous = state.asData?.value;

    if (previous == null || previous.summary == null) {
      state = const AsyncLoading();
    } else {
      state = AsyncData(
        previous.copyWith(query: query, clearRefreshError: true),
      );
    }

    try {
      final summary = await repository.getSummary(vehicleId, query);
      if (seq != _requestSequence || _currentVehicleId != vehicleId) {
        return;
      }
      state = AsyncData(
        AnalyticsState(
          query: query,
          summary: summary,
        ),
      );
    } catch (error, stackTrace) {
      if (seq != _requestSequence || _currentVehicleId != vehicleId) {
        return;
      }
      if (previous?.summary != null) {
        state = AsyncData(
          previous!.copyWith(
            query: query,
            refreshError: error,
          ),
        );
      } else {
        state = AsyncError(error, stackTrace);
      }
    }
  }
}

/// Global provider for [AnalyticsNotifier]. Stays alive across in-app navigation.
final analyticsProvider =
    AsyncNotifierProvider<AnalyticsNotifier, AnalyticsState>(
  AnalyticsNotifier.new,
);
