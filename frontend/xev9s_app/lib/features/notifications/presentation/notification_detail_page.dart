import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/notification_detail_provider.dart';
import '../application/notification_navigation.dart';
import '../domain/app_notification.dart';
import 'widgets/notification_detail_card.dart';

/// Detail screen for a single notification (/notifications/:notificationId) (UC-08).
class NotificationDetailPage extends ConsumerWidget {
  const NotificationDetailPage({super.key, required this.notificationId});

  final String notificationId;

  Future<void> _handleToggleRead(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
  ) async {
    final ok = await ref
        .read(notificationDetailProvider(notificationId).notifier)
        .setRead(!notification.read);
    if (!ok && context.mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        showAppNotificationBanner(
          messenger: messenger,
          title: "Couldn't update. Try again.",
          icon: Icons.error_outline_rounded,
          accentColor: AppTheme.errorColor,
        );
      }
    }
  }

  Future<void> _handleOpenDestination(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
    String targetRoute,
  ) async {
    final vehicles = ref.read(vehiclesControllerProvider).asData?.value;
    final isKnownVehicle =
        vehicles != null &&
        vehicles.any((v) => v.vehicleId == notification.vehicleId);
    if (isKnownVehicle) {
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
    }
    if (context.mounted) context.go(targetRoute);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(notificationDetailProvider(notificationId));
    final vehicleNames = ref.watch(vehicleNameLookupProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/notifications');
            }
          },
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: AsyncValueView<NotificationDetailState>(
            value: detailAsync,
            onRetry: () => ref
                .read(notificationDetailProvider(notificationId).notifier)
                .refresh(),
            data: (detailState) {
              if (detailState.isNotFound || detailState.notification == null) {
                return EmptyState(
                  icon: Icons.notifications_off_outlined,
                  title: 'Notification not found',
                  message: 'This notification could not be found.',
                  actionLabel: 'Back to notifications',
                  onAction: () => context.go('/notifications'),
                );
              }

              final notification = detailState.notification!;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: NotificationDetailCard(
                  notification: notification,
                  vehicleNames: vehicleNames,
                  onOpenDestination: (route) =>
                      _handleOpenDestination(context, ref, notification, route),
                  onToggleRead: () =>
                      _handleToggleRead(context, ref, notification),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
