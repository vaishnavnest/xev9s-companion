import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../domain/command.dart';
import '../../domain/command_status.dart';
import '../controls_view_model.dart';

/// Card representing a single remote command entry in [ControlsHistoryPage].
class ControlsHistoryItemCard extends StatelessWidget {
  const ControlsHistoryItemCard({super.key, required this.command});

  final Command command;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final requestedStr = Formatters.formatDateTime(command.requestedAt);
    final completedStr = ControlsViewModel.completedTimeLabel(command);

    final (
      ChipStatusType chipType,
      IconData chipIcon,
      String chipLabel,
    ) = switch (command.status) {
      CommandStatus.succeeded => (
        ChipStatusType.success,
        Icons.check_circle_outline,
        'Succeeded',
      ),
      CommandStatus.failed => (
        ChipStatusType.error,
        Icons.error_outline,
        'Failed',
      ),
      CommandStatus.timedOut => (
        ChipStatusType.warning,
        Icons.access_time,
        'Timed out',
      ),
      _ => (ChipStatusType.info, Icons.sync, 'In progress'),
    };

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  command.commandType.label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                StatusChip(label: chipLabel, type: chipType, icon: chipIcon),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Requested: $requestedStr',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Completed: $completedStr',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (command.failureReason != null &&
                command.failureReason!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        command.failureReason!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
