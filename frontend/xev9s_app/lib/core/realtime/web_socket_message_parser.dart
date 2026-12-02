import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../features/vehicles/domain/realtime_event.dart';
import 'realtime_service.dart';

/// Holds broadcast stream controllers for [WebSocketRealtimeService].
class RealtimeConnectionChannels {
  final _eventsController = StreamController<RealtimeEvent>.broadcast();
  final _stateController =
      StreamController<RealtimeConnectionState>.broadcast();
  final _resyncController = StreamController<void>.broadcast();
  RealtimeConnectionState currentState = RealtimeConnectionState.disconnected;

  Stream<RealtimeEvent> get events => _eventsController.stream;
  Stream<RealtimeConnectionState> get connectionState =>
      _stateController.stream;
  Stream<void> get onResync => _resyncController.stream;

  void setState(RealtimeConnectionState next) {
    if (currentState == next) return;
    currentState = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  void emitEvent(RealtimeEvent event) {
    if (!_eventsController.isClosed) _eventsController.add(event);
  }

  void emitResync() {
    if (!_resyncController.isClosed) _resyncController.add(null);
  }

  void closeAll() {
    for (final c in [_eventsController, _stateController, _resyncController]) {
      if (!c.isClosed) c.close();
    }
  }
}

/// Builds the authenticated vehicle WebSocket [Uri] for [vehicleId].
Uri buildVehicleWebSocketUri({
  required String wsBaseUrl,
  required String vehicleId,
  required String token,
}) {
  final base = wsBaseUrl.endsWith('/')
      ? wsBaseUrl.substring(0, wsBaseUrl.length - 1)
      : wsBaseUrl;
  return Uri.parse('$base/ws/vehicles/$vehicleId')
      .replace(queryParameters: {'token': token, 'vehicleId': vehicleId});
}

/// Cancels [subscription] and closes [channel] safely, ignoring close errors.
Future<void> closeWebSocketChannel(
  WebSocketChannel? channel,
  StreamSubscription<dynamic>? subscription,
) async {
  await subscription?.cancel();
  try {
    await channel?.sink.close();
  } catch (_) {}
}

/// Pure backoff calculation producing: 1, 2, 4, 8, 16, 30, 30... seconds.
/// Jitter adds up to 250 milliseconds when enabled.
Duration calculateWebSocketBackoff(
  int attempt, {
  bool withJitter = false,
  Random? random,
}) {
  const sequence = [1, 2, 4, 8, 16, 30];
  final baseSeconds = attempt < sequence.length ? sequence[attempt] : 30;
  var duration = Duration(seconds: baseSeconds);
  if (withJitter) {
    final r = random ?? Random();
    duration += Duration(milliseconds: r.nextInt(250));
  }
  return duration;
}

/// Parses a raw WebSocket frame into a [RealtimeEvent], returning `null` if the
/// payload is malformed or not a JSON map.
RealtimeEvent? parseWebSocketRealtimeEvent(
  dynamic raw, {
  String? fallbackVehicleId,
}) {
  if (raw is! String) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;

    if (decoded['event'] is String || decoded['type'] == 'charging_update') {
      return RealtimeEvent.fromJson(decoded);
    }

    if (decoded.containsKey('vehicle_id') ||
        decoded.containsKey('battery_percentage')) {
      final vid = (decoded['vehicle_id'] ?? fallbackVehicleId ?? '') as String;
      final rawTs =
          decoded['timestamp'] as String? ?? decoded['received_at'] as String?;
      final ts = rawTs != null
          ? (DateTime.tryParse(rawTs) ?? DateTime.now().toUtc())
          : DateTime.now().toUtc();
      return RealtimeEvent(
        type: RealtimeEventType.vehicleStatus,
        vehicleId: vid,
        timestamp: ts,
        rawData: decoded,
      );
    }

    return RealtimeEvent.fromJson(decoded);
  } catch (_) {
    return null;
  }
}

/// Returns whether a WebSocket close code/reason indicates an expired or
/// unauthorized token.
bool isWebSocketAuthFailureClose(int? closeCode, String? closeReason) {
  return closeCode == 1008 ||
      closeCode == 4001 ||
      closeCode == 401 ||
      (closeReason != null && closeReason.toLowerCase().contains('token'));
}
