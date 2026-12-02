import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../../application/notification_navigation.dart';
import '../../domain/app_notification.dart';
import '../../domain/notification_enums.dart';
import '../../domain/notification_helpers.dart';
import '../notification_icons.dart';
import '../notifications_view_model.dart';

/// Detail card displaying full notification metadata, message body, and
/// destination/read-toggle actions.
class NotificationDetailCard extends StatelessWidget {
  const NotificationDetailCard({
    super.key,
    required this.notification,
    required this.vehicleNames,
    required this.onOpenDestination,
    required this.onToggleRead,
  });

  final AppNotification notification;
  final Map<String, String> vehicleNames;
  final ValueChanged<String> onOpenDestination;
  final VoidCallback onToggleRead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final severity = severityOf(notification.type);
    final severityColor = notificationSeverityColor(severity, colorScheme);
    final typeLabel = notificationTypeLabel(notification.type);
    final categoryLabel = notificationCategoryLabel(notification.category);
    final vehicleName = lookupVehicleName(vehicleNames, notification.vehicleId);
    final exactTime = formatNotificationExactTime(notification.occurredAt);
    final deepLink = resolveDeepLink(notification);
    final openLabel = openDestinationLabel(notification);

    return Card(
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
                  backgroundColor: severityColor.withValues(alpha: 0.14),
                  child: Icon(
                    notificationIconOf(notification.type),
                    color: severityColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusChip(
                            label: notification.read ? 'Read' : 'Unread',
                            type: notification.read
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
                              NotificationSeverity.info => ChipStatusType.info,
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
            Text(notification.message, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 16),
            _DetailMetaRow(label: 'Category', value: categoryLabel),
            const SizedBox(height: 8),
            _DetailMetaRow(label: 'Vehicle', value: vehicleName),
            const SizedBox(height: 8),
            _DetailMetaRow(label: 'Time', value: exactTime),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (deepLink != null && openLabel != null)
                  FilledButton.icon(
                    key: const Key('open_destination_button'),
                    onPressed: () => onOpenDestination(deepLink),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(openLabel),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('toggle_read_detail_button'),
                    onPressed: onToggleRead,
                    icon: Icon(
                      notification.read
                          ? Icons.mark_email_unread_outlined
                          : Icons.mark_email_read_outlined,
                    ),
                    label: Text(
                      notification.read ? 'Mark as unread' : 'Mark as read',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailMetaRow extends StatelessWidget {
  const _DetailMetaRow({required this.label, required this.value});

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
