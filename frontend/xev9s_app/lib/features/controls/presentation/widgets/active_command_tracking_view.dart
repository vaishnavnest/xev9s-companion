import 'package:material_ui/material_ui.dart';

import '../../application/command_session.dart';
import '../../domain/command_status.dart';
import '../controls_view_model.dart';
import 'command_step_progress_bar.dart';

class ActiveCommandTrackingView extends StatelessWidget {
  const ActiveCommandTrackingView({
    super.key,
    required this.session,
    required this.elapsedSeconds,
    required this.onManualPoll,
  });

  final CommandSession session;
  final int elapsedSeconds;
  final VoidCallback onManualPoll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final command = session.command;
    final typeLabel =
        command?.commandType.label ??
        session.lastAttemptedType?.label ??
        'Command';
    final status = command?.status ?? CommandStatus.submitted;
    final currentStep = ControlsViewModel.progressStepIndex(status);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      typeLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Status: ${status.label}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              ControlsViewModel.formatElapsed(elapsedSeconds),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        CommandStepProgressBar(currentStep: currentStep),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (currentStep + 1) / 4,
            minHeight: 3,
          ),
        ),
        const SizedBox(height: 16),
        if (session.stoppedWaiting)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Still waiting. Check the history later.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (session.waitingTooLong)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.hourglass_bottom,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This is taking longer than expected. We will keep checking.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const Key('command-refresh-status'),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh status'),
                    onPressed: onManualPoll,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
