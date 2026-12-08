import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../app/widgets/app_notification_banner.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import '../domain/notification_helpers.dart';
import 'notifications_provider.dart';
import 'unread_count_provider.dart';

/// Derived lookup map from `vehicleId` to vehicle display name.
final vehicleNameLookupProvider = Provider<Map<String, String>>((ref) {
  final vehiclesAsync = ref.watch(vehiclesControllerProvider);
  final vehicles = vehiclesAsync.asData?.value;
  if (vehicles == null) return const {};
  return {for (final v in vehicles) v.vehicleId: v.displayName};
});

/// Returns the display name for [vehicleId], falling back to `'Vehicle'`.
String lookupVehicleName(Map<String, String> lookup, String vehicleId) {
  final name = lookup[vehicleId];
  if (name == null || name.trim().isEmpty) return 'Vehicle';
  return name;
}

/// Opens a notification:
/// 1. Marks it read optimistically (if unread).
/// 2. If [notification.vehicleId] is in the user's vehicle list and differs from
///    the currently selected vehicle, selects it and shows `"Switched to <vehicle name>"`.
///    If the vehicle is not in the user's list, skips switching and opens the detail route only.
/// 3. Navigates to [resolveDeepLink(notification)] or `/notifications/<id>` if null.
Future<void> openNotification(
  WidgetRef ref,
  BuildContext context,
  AppNotification notification, {
  void Function(String route)? navigate,
}) async {
  if (!notification.read) {
    // ignore: deprecated_member_use
    if (ref.exists(notificationsProvider)) {
      ref
          .read(notificationsProvider.notifier)
          .markRead(notification.notificationId);
    } else {
      final unreadNotifier = ref.read(unreadCountProvider.notifier);
      final repo = ref.read(notificationRepositoryProvider);
      unreadNotifier.applyOptimisticDelta(-1);
      repo.setRead(notification.notificationId, true).catchError((_) {
        unreadNotifier.applyOptimisticDelta(1);
        return notification;
      });
    }
  }

  final go = navigate ?? ref.read(routerProvider).go;
  final detailRoute =
      '/notifications/${Uri.encodeComponent(notification.notificationId)}';

  final vehicles = ref.read(vehiclesControllerProvider).asData?.value;
  final isKnownVehicle =
      vehicles != null &&
      vehicles.any((v) => v.vehicleId == notification.vehicleId);

  if (!isKnownVehicle) {
    go(detailRoute);
    return;
  }

  final selectedVehicleId = ref.read(selectedVehicleProvider);
  if (selectedVehicleId != notification.vehicleId) {
    await ref
        .read(selectedVehicleProvider.notifier)
        .select(notification.vehicleId);
    final name = lookupVehicleName(
      ref.read(vehicleNameLookupProvider),
      notification.vehicleId,
    );
    if (context.mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        showAppNotificationBanner(
          messenger: messenger,
          title: 'Switched to $name',
          icon: Icons.directions_car_rounded,
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  final target = resolveDeepLink(notification) ?? detailRoute;
  go(target);
}
