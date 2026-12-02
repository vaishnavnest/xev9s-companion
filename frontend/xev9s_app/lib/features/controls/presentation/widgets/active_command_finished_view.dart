import 'package:material_ui/material_ui.dart';

import '../../application/command_session.dart';
import '../../domain/command_status.dart';
import '../../domain/command_type.dart';
import '../controls_view_model.dart';
import 'command_step_progress_bar.dart';

class ActiveCommandFinishedView extends StatelessWidget {
  const ActiveCommandFinishedView({
    super.key,
    required this.session,
    required this.onRetry,
    required this.onDismiss,
    required this.onRetryStatusRefresh,
  });

  final CommandSession session;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;
  final VoidCallback onRetryStatusRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final command = session.command;
    final status = command?.status ?? CommandStatus.unknown;
    final type =
        command?.commandType ??
        session.lastAttemptedType ??
        CommandType.unknown;

    if (status == CommandStatus.succeeded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CommandStepProgressBar(currentStep: 3, isFinal: true),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.check_circle,
                color: theme.colorScheme.primary,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ControlsViewModel.successTitle(type),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (session.refreshFailed) ...[
            Text(
              "Command succeeded, but we couldn't refresh the vehicle state.",
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('command-dismiss'),
                  onPressed: onDismiss,
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  key: const Key('command-retry-refresh'),
                  onPressed: onRetryStatusRefresh,
                  child: const Text('Retry refresh'),
                ),
              ],
            ),
          ] else ...[
            Text(
              'Vehicle state successfully verified.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('command-dismiss'),
                onPressed: onDismiss,
                child: const Text('Dismiss'),
              ),
            ),
          ],
        ],
      );
    }

    final isTimeout = status == CommandStatus.timedOut;
    final reason =
        command?.failureReason ?? 'The vehicle did not complete the request.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CommandStepProgressBar(
          currentStep: 3,
          isFinal: true,
          isError: true,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(
              isTimeout ? Icons.timer_off_outlined : Icons.error_outline,
              color: theme.colorScheme.error,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isTimeout
                    ? 'The vehicle did not respond in time'
                    : 'Command failed',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: isTimeout ? FontWeight.w600 : FontWeight.bold,
                  color: isTimeout ? null : theme.colorScheme.error,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (isTimeout)
          Text(
            'The request timed out before the vehicle could confirm execution.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Text(reason, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('command-dismiss'),
              onPressed: onDismiss,
              child: const Text('Dismiss'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('command-retry'),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ],
    );
  }
}
