import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../features/vehicles/domain/realtime_event.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../storage/token_storage.dart';
import 'realtime_service.dart';
import 'web_socket_message_parser.dart';

typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);

/// Production implementation of [RealtimeService] over WebSocket protocol.
class WebSocketRealtimeService implements RealtimeService {
  WebSocketRealtimeService({
    required this.tokenStorage,
    this.apiClient,
    String? wsBaseUrl,
    WebSocketChannelFactory? channelFactory,
    Random? random,
  }) : _wsBaseUrl = wsBaseUrl ?? AppConfig.wsBaseUrl,
       _channelFactory = channelFactory ?? WebSocketChannel.connect,
       _random = random ?? Random();

  final TokenStorage tokenStorage;
  final ApiClient? apiClient;
  final String _wsBaseUrl;
  final WebSocketChannelFactory _channelFactory;
  final Random _random;

  final _channels = RealtimeConnectionChannels();
  String? _currentVehicleId;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _channelSubscription;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  bool _isExplicitlyDisconnected = true;
  bool _isReconnecting = false;

  @override
  Stream<RealtimeEvent> get events => _channels.events;

  @override
  Stream<RealtimeConnectionState> get connectionState =>
      _channels.connectionState;

  @override
  RealtimeConnectionState get currentConnectionState => _channels.currentState;

  @override
  Stream<void> get onResync => _channels.onResync;

  /// Pure backoff calculation producing: 1, 2, 4, 8, 16, 30, 30... seconds.
  /// Jitter adds up to 250 milliseconds when enabled.
  static Duration calculateBackoff(
    int attempt, {
    bool withJitter = false,
    Random? random,
  }) => calculateWebSocketBackoff(
    attempt,
    withJitter: withJitter,
    random: random,
  );

  @override
  Future<void> connect({String? vehicleId}) async {
    _isExplicitlyDisconnected = false;
    _currentVehicleId = vehicleId;
    _reconnectTimer?.cancel();
    await _closeChannel();

    _channels.setState(
      _reconnectAttempts > 0
          ? RealtimeConnectionState.reconnecting
          : RealtimeConnectionState.connecting,
    );

    final token = await tokenStorage.getAccessToken();
    final vid = _currentVehicleId;
    if (token == null || token.isEmpty || vid == null || vid.isEmpty) {
      _channels.setState(RealtimeConnectionState.disconnected);
      return;
    }

    try {
      final uri = buildVehicleWebSocketUri(
        wsBaseUrl: _wsBaseUrl,
        vehicleId: vid,
        token: token,
      );
      final channel = _channelFactory(uri);
      _channel = channel;
      _channelSubscription = channel.stream.listen(
        (raw) {
          final event = parseWebSocketRealtimeEvent(
            raw,
            fallbackVehicleId: _currentVehicleId,
          );
          if (event != null) _channels.emitEvent(event);
        },
        onError: (_) => _handleDisconnectAndScheduleRetry(),
        onDone: _onChannelDone,
        cancelOnError: true,
      );

      await channel.ready;
      try {
        channel.sink.add(jsonEncode({'token': token}));
      } catch (_) {}

      final wasReconnecting = _isReconnecting || _reconnectAttempts > 0;
      _reconnectAttempts = 0;
      _isReconnecting = false;
      _channels.setState(RealtimeConnectionState.connected);
      if (wasReconnecting) _channels.emitResync();
    } catch (_) {
      _handleDisconnectAndScheduleRetry();
    }
  }

  void _onChannelDone() {
    if (isWebSocketAuthFailureClose(
      _channel?.closeCode,
      _channel?.closeReason,
    )) {
      _handleTokenExpiryAndRetry();
    } else {
      _handleDisconnectAndScheduleRetry();
    }
  }

  Future<void> _handleTokenExpiryAndRetry() async {
    if (_isExplicitlyDisconnected) return;
    if (apiClient != null) {
      try {
        await apiClient!.get<void>('/auth/me', parse: (_) {});
      } catch (_) {}
    }
    _handleDisconnectAndScheduleRetry();
  }

  void _handleDisconnectAndScheduleRetry() {
    if (_isExplicitlyDisconnected) {
      _channels.setState(RealtimeConnectionState.disconnected);
      return;
    }
    _isReconnecting = true;
    _channels.setState(RealtimeConnectionState.reconnecting);

    final delay = calculateBackoff(
      _reconnectAttempts++,
      withJitter: true,
      random: _random,
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (!_isExplicitlyDisconnected) connect(vehicleId: _currentVehicleId);
    });
  }

  Future<void> _closeChannel() async {
    final ch = _channel;
    final sub = _channelSubscription;
    _channel = null;
    _channelSubscription = null;
    await closeWebSocketChannel(ch, sub);
  }

  void _resetFlagsAndTimer() {
    _isExplicitlyDisconnected = true;
    _isReconnecting = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  @override
  Future<void> disconnect() async {
    _resetFlagsAndTimer();
    _reconnectAttempts = 0;
    await _closeChannel();
    _channels.setState(RealtimeConnectionState.disconnected);
  }

  @override
  void dispose() {
    _resetFlagsAndTimer();
    _channelSubscription?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _channels.closeAll();
  }
}
