import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../vehicles/selected_vehicle_provider.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import 'notifications_state.dart';
import 'unread_count_provider.dart';

class NotificationsMutationsCoordinator {
  NotificationsMutationsCoordinator({
    required this.ref,
    required this.getRepository,
    required this.getState,
    required this.setState,
  });

  final Ref ref;
  final NotificationRepository? Function() getRepository;
  final NotificationsState? Function() getState;
  final void Function(NotificationsState next) setState;

  Future<bool> setRead(String id, bool read) async {
    final repository = getRepository();
    if (repository == null) return false;

    final current = getState();
    final existingIdx =
        current?.items.indexWhere((n) => n.notificationId == id) ?? -1;
    final previousItem = existingIdx != -1 ? current!.items[existingIdx] : null;
    final didChangeState = previousItem == null
        ? true
        : previousItem.read != read;

    if (previousItem != null && didChangeState) {
      final updatedItems = List<AppNotification>.from(current!.items);
      updatedItems[existingIdx] = previousItem.copyWith(read: read);
      setState(current.copyWith(items: List.unmodifiable(updatedItems)));
    }
    if (didChangeState) {
      ref
          .read(unreadCountProvider.notifier)
          .applyOptimisticDelta(read ? -1 : 1);
    }

    try {
      final serverItem = await repository.setRead(id, read);
      final latest = getState();
      if (latest != null) {
        final idx = latest.items.indexWhere((n) => n.notificationId == id);
        if (idx != -1) {
          final updatedItems = List<AppNotification>.from(latest.items);
          updatedItems[idx] = serverItem;
          setState(latest.copyWith(items: List.unmodifiable(updatedItems)));
        }
      }
      return true;
    } catch (_) {
      final latest = getState();
      if (latest != null && previousItem != null && didChangeState) {
        final idx = latest.items.indexWhere((n) => n.notificationId == id);
        if (idx != -1) {
          final rolledBack = List<AppNotification>.from(latest.items);
          rolledBack[idx] = previousItem;
          setState(latest.copyWith(items: List.unmodifiable(rolledBack)));
        }
      }
      if (didChangeState) {
        ref
            .read(unreadCountProvider.notifier)
            .applyOptimisticDelta(read ? 1 : -1);
      }
      return false;
    }
  }

  Future<int?> markAllRead() async {
    final repository = getRepository();
    if (repository == null) return null;

    final current = getState();
    final previousItems = current?.items;
    final previousUnread = ref.read(unreadCountProvider);
    final vehicleId = (current?.filters.currentVehicleOnly ?? false)
        ? ref.read(selectedVehicleProvider)
        : null;

    if (current != null) {
      final allRead = current.items
          .map((n) => n.read ? n : n.copyWith(read: true))
          .toList(growable: false);
      setState(current.copyWith(items: allRead));
    }
    if (vehicleId == null) {
      ref.read(unreadCountProvider.notifier).setCount(0);
    }

    try {
      final updatedCount = await repository.markAllRead(vehicleId: vehicleId);
      if (vehicleId == null) {
        ref.read(unreadCountProvider.notifier).setCount(0);
      } else {
        await ref.read(unreadCountProvider.notifier).reconcile();
      }
      return updatedCount;
    } catch (_) {
      final latest = getState();
      if (latest != null && previousItems != null) {
        setState(latest.copyWith(items: previousItems));
      }
      ref.read(unreadCountProvider.notifier).setCount(previousUnread);
      return null;
    }
  }

  Future<bool> deleteNotification(String id) async {
    final repository = getRepository();
    final current = getState();
    if (repository == null || current == null) return false;
    final idx = current.items.indexWhere((n) => n.notificationId == id);
    if (idx == -1) return false;

    final removed = current.items[idx];
    final updatedItems = List<AppNotification>.from(current.items)
      ..removeAt(idx);
    setState(current.copyWith(items: List.unmodifiable(updatedItems)));
    if (!removed.read) {
      ref.read(unreadCountProvider.notifier).applyOptimisticDelta(-1);
    }

    try {
      await repository.delete(id);
      return true;
    } catch (_) {
      final latest = getState();
      if (latest != null) {
        final restored = List<AppNotification>.from(latest.items);
        restored.insert(idx.clamp(0, restored.length), removed);
        setState(latest.copyWith(items: List.unmodifiable(restored)));
      }
      if (!removed.read) {
        ref.read(unreadCountProvider.notifier).applyOptimisticDelta(1);
      }
      return false;
    }
  }

  Future<int?> deleteSelected(List<String> ids) async {
    final repository = getRepository();
    final current = getState();
    if (repository == null || current == null || ids.isEmpty) return null;

    final idSet = ids.toSet();
    final previousItems = current.items;
    final unreadRemoved = previousItems
        .where((n) => idSet.contains(n.notificationId) && !n.read)
        .length;
    final remaining = previousItems
        .where((n) => !idSet.contains(n.notificationId))
        .toList(growable: false);

    setState(current.copyWith(items: remaining));
    if (unreadRemoved > 0) {
      ref
          .read(unreadCountProvider.notifier)
          .applyOptimisticDelta(-unreadRemoved);
    }

    try {
      return await repository.deleteMany(ids);
    } catch (_) {
      final latest = getState();
      if (latest != null) setState(latest.copyWith(items: previousItems));
      if (unreadRemoved > 0) {
        ref
            .read(unreadCountProvider.notifier)
            .applyOptimisticDelta(unreadRemoved);
      }
      return null;
    }
  }
}
