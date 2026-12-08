import '../../../core/constants/app_constants.dart';
import '../../vehicles/domain/vehicle_status.dart';
import '../domain/charging_overview.dart';
import '../domain/charging_schedule.dart';
import '../domain/charging_session.dart';

/// Resolves the device's local timezone to an IANA identifier accepted by
/// Python `ZoneInfo` on the backend and simulator.
String resolveLocalIanaTimezone([DateTime? localNow]) {
  final local = localNow ?? DateTime.now();
  final name = local.timeZoneName.trim();
  if (name == 'UTC' || name.contains('/')) {
    return name;
  }

  final totalMinutes = local.timeZoneOffset.inMinutes;
  if (totalMinutes == 0) return 'UTC';

  const fractionalOffsets = <int, String>{
    330: 'Asia/Kolkata',
    345: 'Asia/Kathmandu',
    210: 'Asia/Tehran',
    270: 'Asia/Kabul',
    390: 'Asia/Yangon',
    525: 'Australia/Eucla',
    570: 'Australia/Darwin',
    630: 'Australia/Lord_Howe',
    765: 'Pacific/Chatham',
    -210: 'America/St_Johns',
  };
  final mapped = fractionalOffsets[totalMinutes];
  if (mapped != null) return mapped;

  if (totalMinutes % 60 == 0) {
    final hours = totalMinutes ~/ 60;
    if (hours >= -12 && hours <= 14) {
      // Etc/GMT uses POSIX inverted signs: UTC+5 is Etc/GMT-5.
      return hours > 0 ? 'Etc/GMT-$hours' : 'Etc/GMT+${hours.abs()}';
    }
  }

  return 'UTC';
}

/// Builds the JSON payload for `PUT /vehicles/{id}/charging/preferences`.
Map<String, dynamic> buildChargingPreferencesPayload({
  required int targetPercent,
  required ChargingSchedule? schedule,
  required String timezone,
  required bool stopChargingAtTarget,
}) {
  final scheduleEnabled = schedule?.enabled ?? false;
  return {
    'target_percentage': targetPercent.toDouble(),
    'schedule_enabled': scheduleEnabled,
    if (scheduleEnabled && schedule?.startTime != null)
      'scheduled_start_time': schedule!.startTime!.toApi(),
    if (scheduleEnabled && schedule?.endTime != null)
      'scheduled_end_time': schedule!.endTime!.toApi(),
    'scheduled_days': scheduleEnabled && schedule != null
        ? schedule.daysOfWeek.map((d) => d.toBackendWeekday()).toList()
        : <String>[],
    'timezone': timezone,
    'stop_charging_at_target': stopChargingAtTarget,
  };
}

/// Builds query parameters for `GET /vehicles/{id}/charging/sessions`.
Map<String, dynamic> buildChargingSessionsQuery({
  int? page,
  int? pageSize,
  ChargingState? status,
  DateTime? from,
  DateTime? to,
  String? sort,
}) {
  final limit = (pageSize ?? AppConstants.sessionsPageSize).clamp(1, 100);
  final currentPage = (page ?? 1) < 1 ? 1 : (page ?? 1);
  final offset = (currentPage - 1) * limit;

  final query = <String, dynamic>{
    'limit': limit,
    'offset': offset,
    'page': currentPage,
    'page_size': limit,
  };

  if (status != null) {
    final mappedStatus = _mapChargingStatusToQuery(status);
    if (mappedStatus != null) query['status'] = mappedStatus;
  }
  if (from != null) query['from'] = from.toUtc().toIso8601String();
  if (to != null) query['to'] = to.toUtc().toIso8601String();
  if (sort != null && sort.isNotEmpty) query['sort'] = sort;
  return query;
}

String? _mapChargingStatusToQuery(ChargingState status) {
  switch (status) {
    case ChargingState.charging:
      return 'active';
    case ChargingState.paused:
      return 'paused';
    case ChargingState.completed:
      return 'completed';
    case ChargingState.interrupted:
      return 'interrupted';
    case ChargingState.connected:
    case ChargingState.notConnected:
    case ChargingState.unknown:
      return null;
  }
}

/// Parses a [ChargingOverview] JSON response, defaulting `null` to
/// [ChargingState.notConnected].
ChargingOverview parseChargingOverviewJson(Object? json) {
  if (json == null) {
    return const ChargingOverview(state: ChargingState.notConnected);
  }
  if (json is! Map<String, dynamic>) {
    throw const FormatException('Expected JSON map for ChargingOverview');
  }
  return ChargingOverview.fromJson(json);
}

/// Parses a [ChargingSession] JSON object.
ChargingSession parseChargingSessionJson(Object? json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('Expected JSON map for ChargingSession');
  }
  return ChargingSession.fromJson(json);
}
