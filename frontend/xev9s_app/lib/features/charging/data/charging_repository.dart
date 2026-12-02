import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers.dart';
import '../../vehicles/domain/vehicle_status.dart';
import '../domain/charging_overview.dart';
import '../domain/charging_schedule.dart';
import '../domain/charging_session.dart';
import 'charging_api_mapper.dart';

/// Abstract contract for vehicle charging operations (UC-04).
abstract class ChargingRepository {
  /// Fetches the live charging overview for [vehicleId].
  Future<ChargingOverview> getOverview(String vehicleId);

  /// Sets the charging target percentage for [vehicleId].
  Future<ChargingOverview> setTarget(String vehicleId, int targetPercent);

  /// Saves or updates the recurring charging schedule for [vehicleId].
  Future<ChargingOverview> saveSchedule(
    String vehicleId,
    ChargingSchedule schedule,
  );

  /// Deletes/clears the recurring charging schedule for [vehicleId].
  Future<ChargingOverview> deleteSchedule(String vehicleId);

  /// Retrieves a paginated list of charging sessions for [vehicleId].
  Future<PagedResult<ChargingSession>> listSessions(
    String vehicleId, {
    int? page,
    int? pageSize,
    ChargingState? status,
    DateTime? from,
    DateTime? to,
    String? sort,
  });

  /// Fetches details of a specific charging session.
  Future<ChargingSession> getSession(String vehicleId, String sessionId);
}

/// Production implementation of [ChargingRepository] backed by [ApiClient].
class ApiChargingRepository implements ChargingRepository {
  ApiChargingRepository({required this.apiClient});

  final ApiClient apiClient;
  final Map<String, ChargingOverview> _cachedOverviews = {};

  @override
  Future<ChargingOverview> getOverview(String vehicleId) async {
    try {
      final overview = await apiClient.get<ChargingOverview>(
        '/vehicles/$vehicleId/charging',
        parse: parseChargingOverviewJson,
      );
      _cachedOverviews[vehicleId] = overview;
      return overview;
    } on AppError catch (e) {
      if (e.kind == AppErrorKind.malformed && e.message.contains('Null')) {
        const empty = ChargingOverview(state: ChargingState.notConnected);
        _cachedOverviews[vehicleId] = empty;
        return empty;
      }
      rethrow;
    }
  }

  Future<ChargingOverview> _putPreferences(
    String vehicleId, {
    required int targetPercent,
    required ChargingSchedule? schedule,
  }) async {
    final current = _cachedOverviews[vehicleId];
    final body = buildChargingPreferencesPayload(
      targetPercent: targetPercent,
      schedule: schedule,
      timezone: current?.timezone ?? 'UTC',
      stopChargingAtTarget: current?.stopChargingAtTarget ?? true,
    );
    final updated = await apiClient.put<ChargingOverview>(
      '/vehicles/$vehicleId/charging/preferences',
      body: body,
      parse: parseChargingOverviewJson,
    );
    _cachedOverviews[vehicleId] = updated;
    return updated;
  }

  @override
  Future<ChargingOverview> setTarget(String vehicleId, int targetPercent) {
    final current = _cachedOverviews[vehicleId];
    return _putPreferences(
      vehicleId,
      targetPercent: targetPercent,
      schedule: current?.schedule,
    );
  }

  @override
  Future<ChargingOverview> saveSchedule(
    String vehicleId,
    ChargingSchedule schedule,
  ) {
    final current = _cachedOverviews[vehicleId];
    return _putPreferences(
      vehicleId,
      targetPercent: current?.targetPercent ?? 80,
      schedule: schedule,
    );
  }

  @override
  Future<ChargingOverview> deleteSchedule(String vehicleId) {
    final current = _cachedOverviews[vehicleId];
    return _putPreferences(
      vehicleId,
      targetPercent: current?.targetPercent ?? 80,
      schedule: const ChargingSchedule(enabled: false),
    );
  }

  @override
  Future<PagedResult<ChargingSession>> listSessions(
    String vehicleId, {
    int? page,
    int? pageSize,
    ChargingState? status,
    DateTime? from,
    DateTime? to,
    String? sort,
  }) {
    final query = buildChargingSessionsQuery(
      page: page,
      pageSize: pageSize,
      status: status,
      from: from,
      to: to,
      sort: sort,
    );
    return apiClient.getPaged<ChargingSession>(
      '/vehicles/$vehicleId/charging/sessions',
      query: query,
      parseItem: parseChargingSessionJson,
    );
  }

  @override
  Future<ChargingSession> getSession(String vehicleId, String sessionId) {
    return apiClient.get<ChargingSession>(
      '/vehicles/$vehicleId/charging/sessions/$sessionId',
      parse: parseChargingSessionJson,
    );
  }
}

/// Provider for [ChargingRepository]. Overridable in tests.
final chargingRepositoryProvider = Provider<ChargingRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ApiChargingRepository(apiClient: apiClient);
});
