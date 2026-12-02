import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/domain/realtime_event.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';

/// Overridable provider exposing [AppConfig.realtimeMode] for testability.
final realtimeModeProvider = Provider<RealtimeMode>((ref) {
  return AppConfig.realtimeMode;
});

/// Always-active (non-auto-disposed) notifier tracking the total unread
/// notification count across all of the user's vehicles (UC-08).
class UnreadCountNotifier extends Notifier<int> {
  late NotificationRepository _repository;
  Timer? _refreshTimer;
  AppLifecycleListener? _lifecycleListener;
  final Set<String> _knownLiveIds = <String>{};
  bool _isReconciling = false;

  @override
  int build() {
    _repository = ref.watch(notificationRepositoryProvider);
    final authState = ref.watch(authControllerProvider);
    final realtimeMode = ref.watch(realtimeModeProvider);

    _cancelTimer();
    _disposeLifecycle();
    ref.onDispose(() {
      _cancelTimer();
      _disposeLifecycle();
    });

    if (authState is! AuthAuthenticated) {
      _knownLiveIds.clear();
      return 0;
    }

    _registerLifecycleListener();

    // Load initial count after login / when vehicles list becomes ready.
    ref.listen<AsyncValue<dynamic>>(vehiclesControllerProvider, (prev, next) {
      if (prev is! AsyncData && next is AsyncData) {
        reconcile();
      }
    });
    Future.microtask(reconcile);

    // Increment on new unread live notifications (de-duplicated by ID).
    ref.listen<AsyncValue<RealtimeEvent>>(realtimeEventsProvider, (prev, next) {
      next.whenData(_handleRealtimeEvent);
    });

    // Reconcile on every resync signal.
    ref.listen<AsyncValue<void>>(realtimeResyncProvider, (prev, next) {
      next.whenData((_) => reconcile());
    });

    // Reconcile on reconnect and manage periodic fallback timer.
    ref.listen<AsyncValue<RealtimeConnectionState>>(
      realtimeConnectionStateProvider,
      (prev, next) {
        final prevState = prev?.asData?.value;
        final nextState = next.asData?.value;
        _syncRefreshTimer(realtimeMode, nextState);
        if (prevState != RealtimeConnectionState.connected &&
            nextState == RealtimeConnectionState.connected) {
          reconcile();
        }
      },
    );

    final initialConnState = ref
        .read(realtimeServiceProvider)
        .currentConnectionState;
    _syncRefreshTimer(realtimeMode, initialConnState);

    return 0;
  }

  void _registerLifecycleListener() {
    try {
      _lifecycleListener = AppLifecycleListener(onResume: onAppResumed);
    } catch (_) {
      // WidgetsBinding may not be initialized in pure Dart unit tests.
    }
  }

  void _disposeLifecycle() {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
  }

  void _cancelTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _syncRefreshTimer(
    RealtimeMode mode,
    RealtimeConnectionState? connState,
  ) {
    final shouldPoll =
        mode == RealtimeMode.polling ||
        connState == null ||
        connState == RealtimeConnectionState.disconnected;
    if (shouldPoll) {
      if (_refreshTimer == null || !_refreshTimer!.isActive) {
        _refreshTimer = Timer.periodic(
          const Duration(seconds: AppConstants.unreadCountRefreshSeconds),
          (_) => reconcile(),
        );
      }
    } else {
      _cancelTimer();
    }
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    if (event.type != RealtimeEventType.notificationCreated) return;
    final raw = event.rawData;
    if (raw == null) return;
    try {
      final notification = AppNotification.fromJson(raw);
      if (_knownLiveIds.add(notification.notificationId) &&
          !notification.read) {
        applyOptimisticDelta(1);
      }
    } catch (_) {
      // Ignore malformed live payloads.
    }
  }

  /// Called when the app returns to the foreground.
  Future<void> onAppResumed() => reconcile();

  /// Reconciles the unread count with the server. The server value always wins.
  Future<void> reconcile() async {
    if (_isReconciling) return;
    final authState = ref.read(authControllerProvider);
    if (authState is! AuthAuthenticated) return;

    _isReconciling = true;
    try {
      final serverCount = await _repository.unreadCount();
      if (ref.read(authControllerProvider) is AuthAuthenticated) {
        state = serverCount < 0 ? 0 : serverCount;
      }
    } catch (_) {
      // Keep last known count on transient failure.
    } finally {
      _isReconciling = false;
    }
  }

  /// Applies an optimistic delta (e.g. -1 when marking read, +1 when marking unread).
  void applyOptimisticDelta(int delta) {
    final next = state + delta;
    state = next < 0 ? 0 : next;
  }

  /// Sets count directly (e.g. 0 after markAllRead succeeds).
  void setCount(int count) {
    state = count < 0 ? 0 : count;
  }

  /// Resets unread count state (e.g. on logout).
  void reset() {
    _cancelTimer();
    _knownLiveIds.clear();
    state = 0;
  }
}

/// Global, non-auto-disposed provider for the unread notification count.
final unreadCountProvider = NotifierProvider<UnreadCountNotifier, int>(
  UnreadCountNotifier.new,
);
