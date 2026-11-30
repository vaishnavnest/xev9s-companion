import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import 'notifications_provider.dart';
import 'unread_count_provider.dart';

/// State representing a loaded notification detail or an explicit 404 not-found state.
class NotificationDetailState extends Equatable {
  const NotificationDetailState._({
    this.notification,
    this.isNotFound = false,
  });

  const NotificationDetailState.found(AppNotification notification)
      : this._(notification: notification, isNotFound: false);

  const NotificationDetailState.notFound()
      : this._(notification: null, isNotFound: true);

  final AppNotification? notification;
  final bool isNotFound;

  @override
  List<Object?> get props => [notification, isNotFound];
}

/// AsyncNotifier family loading a single [AppNotification] directly by ID
/// so deep links and browser reloads work independently of list pagination.
class NotificationDetailNotifier extends AsyncNotifier<NotificationDetailState> {
  NotificationDetailNotifier(this.arg);

  final String arg;
  NotificationRepository? _repository;

  @override
  FutureOr<NotificationDetailState> build() async {
    _repository = ref.watch(notificationRepositoryProvider);
    return _fetchAndAutoMarkRead();
  }

  Future<NotificationDetailState> _fetchAndAutoMarkRead() async {
    try {
      final loaded = await _repository!.get(arg);
      if (!loaded.read) {
        // Optimistically mark as read on open.
        final optimistic = loaded.copyWith(read: true);
        ref.read(unreadCountProvider.notifier).applyOptimisticDelta(-1);
        _syncListIfLoaded(optimistic);
        unawaited(_commitAutoMarkRead(loaded));
        return NotificationDetailState.found(optimistic);
      }
      return NotificationDetailState.found(loaded);
    } on AppError catch (e) {
      if (e.httpStatus == 404 || e.code == ApiErrorCode.notFound) {
        return const NotificationDetailState.notFound();
      }
      rethrow;
    }
  }

  Future<void> _commitAutoMarkRead(AppNotification original) async {
    try {
      final serverUpdated = await _repository!.setRead(arg, true);
      state = AsyncData(NotificationDetailState.found(serverUpdated));
      _syncListIfLoaded(serverUpdated);
    } catch (_) {
      // Roll back optimistic state on failure.
      ref.read(unreadCountProvider.notifier).applyOptimisticDelta(1);
      state = AsyncData(NotificationDetailState.found(original));
      _syncListIfLoaded(original);
    }
  }

  void _syncListIfLoaded(AppNotification updated) {
    // ignore: deprecated_member_use
    if (ref.exists(notificationsProvider)) {
      ref.read(notificationsProvider.notifier).syncItemReadState(updated);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading<NotificationDetailState>();
    state = await AsyncValue.guard(_fetchAndAutoMarkRead);
  }

  /// Toggles read/unread state from the detail screen with optimistic update + rollback.
  Future<bool> setRead(bool read) async {
    final current = state.asData?.value.notification;
    final repo = _repository;
    if (current == null || repo == null) return false;
    if (current.read == read) return true;

    final optimistic = current.copyWith(read: read);
    state = AsyncData(NotificationDetailState.found(optimistic));
    ref
        .read(unreadCountProvider.notifier)
        .applyOptimisticDelta(read ? -1 : 1);
    _syncListIfLoaded(optimistic);

    try {
      final serverUpdated = await repo.setRead(arg, read);
      state = AsyncData(NotificationDetailState.found(serverUpdated));
      _syncListIfLoaded(serverUpdated);
      return true;
    } catch (_) {
      state = AsyncData(NotificationDetailState.found(current));
      ref
          .read(unreadCountProvider.notifier)
          .applyOptimisticDelta(read ? 1 : -1);
      _syncListIfLoaded(current);
      return false;
    }
  }
}

/// Family provider for [NotificationDetailNotifier].
final notificationDetailProvider = AsyncNotifierProvider.family<
    NotificationDetailNotifier, NotificationDetailState, String>(
  NotificationDetailNotifier.new,
);
