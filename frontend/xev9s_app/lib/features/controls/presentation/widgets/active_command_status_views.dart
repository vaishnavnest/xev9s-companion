import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/command_session.dart';

class ActiveCommandSubmittingView extends StatelessWidget {
  const ActiveCommandSubmittingView({super.key, required this.session});

  final CommandSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typeLabel = session.lastAttemptedType?.label ?? 'Command';

    return Row(
      children: [
        const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sending request...',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Submitting $typeLabel to vehicle',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ActiveCommandUnconfirmedView extends StatelessWidget {
  const ActiveCommandUnconfirmedView({super.key, required this.onConfirmRetry});

  final VoidCallback onConfirmRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: theme.colorScheme.error,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "We couldn't confirm that the request was sent.",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'A connection issue occurred while dispatching the command. You can safely try again without duplicating the request.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('command-check-history'),
              onPressed: () => context.go('/controls/history'),
              child: const Text('Check history'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('command-retry-unconfirmed'),
              onPressed: onConfirmRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ],
    );
  }
}
