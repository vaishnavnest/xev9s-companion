import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/notification_detail_provider.dart';
import '../application/notification_navigation.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';
import '../domain/notification_helpers.dart';
import 'notification_icons.dart';
import 'notifications_view_model.dart';

/// Detail screen for a single notification (/notifications/:notificationId) (UC-08).
class NotificationDetailPage extends ConsumerWidget {
  const NotificationDetailPage({
    super.key,
    required this.notificationId,
  });

  final String notificationId;

  Future<void> _handleToggleRead(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
  ) async {
    final targetRead = !notification.read;
    final ok = await ref
        .read(notificationDetailProvider(notificationId).notifier)
        .setRead(targetRead);
    if (!ok && context.mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't update. Try again.")),
        );
    }
  }

  Future<void> _handleOpenDestination(
    BuildContext context,
    WidgetRef ref,
    AppNotification notification,
    String targetRoute,
  ) async {
    final vehicles = ref.read(vehiclesControllerProvider).asData?.value;
    final isKnownVehicle = vehicles != null &&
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
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Switched to $name'),
                duration: const Duration(seconds: 3),
              ),
            );
        }
      }
    }
    if (context.mounted) {
      context.go(targetRoute);
    }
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

              final n = detailState.notification!;
              final theme = Theme.of(context);
              final colorScheme = theme.colorScheme;
              final severity = severityOf(n.type);
              final severityColor =
                  notificationSeverityColor(severity, colorScheme);
              final typeLabel = notificationTypeLabel(n.type);
              final categoryLabel = notificationCategoryLabel(n.category);
              final vehicleName = lookupVehicleName(vehicleNames, n.vehicleId);
              final exactTime = formatNotificationExactTime(n.occurredAt);
              final deepLink = resolveDeepLink(n);
              final openLabel = openDestinationLabel(n);

              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor:
                                  severityColor.withValues(alpha: 0.14),
                              child: Icon(
                                notificationIconOf(n.type),
                                color: severityColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    n.title,
                                    style:
                                        theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      StatusChip(
                                        label: n.read ? 'Read' : 'Unread',
                                        type: n.read
                                            ? ChipStatusType.info
                                            : ChipStatusType.warning,
                                      ),
                                      StatusChip(
                                        label: typeLabel,
                                        type: switch (severity) {
                                          NotificationSeverity.warning =>
                                            ChipStatusType.warning,
                                          NotificationSeverity.success =>
                                            ChipStatusType.success,
                                          NotificationSeverity.info =>
                                            ChipStatusType.info,
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          n.message,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 20),
                        const Divider(height: 1),
                        const SizedBox(height: 16),
                        _DetailMetaRow(
                          label: 'Category',
                          value: categoryLabel,
                        ),
                        const SizedBox(height: 8),
                        _DetailMetaRow(
                          label: 'Vehicle',
                          value: vehicleName,
                        ),
                        const SizedBox(height: 8),
                        _DetailMetaRow(
                          label: 'Time',
                          value: exactTime,
                        ),
                        const SizedBox(height: 24),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            if (deepLink != null && openLabel != null)
                              FilledButton.icon(
                                key: const Key('open_destination_button'),
                                onPressed: () => _handleOpenDestination(
                                  context,
                                  ref,
                                  n,
                                  deepLink,
                                ),
                                icon: const Icon(Icons.open_in_new),
                                label: Text(openLabel),
                              ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: OutlinedButton.icon(
                                key: const Key('toggle_read_detail_button'),
                                onPressed: () =>
                                    _handleToggleRead(context, ref, n),
                                icon: Icon(
                                  n.read
                                      ? Icons.mark_email_unread_outlined
                                      : Icons.mark_email_read_outlined,
                                ),
                                label: Text(
                                  n.read ? 'Mark as unread' : 'Mark as read',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DetailMetaRow extends StatelessWidget {
  const _DetailMetaRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
