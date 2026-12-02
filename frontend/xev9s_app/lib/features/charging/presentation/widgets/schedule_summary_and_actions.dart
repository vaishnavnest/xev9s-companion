import 'package:material_ui/material_ui.dart';

class ScheduleSummaryAndActions extends StatelessWidget {
  const ScheduleSummaryAndActions({
    super.key,
    required this.summary,
    required this.validationError,
    required this.errorMessage,
    required this.showDelete,
    required this.canSave,
    required this.isSaving,
    required this.onDelete,
    required this.onSave,
  });

  final String summary;
  final String? validationError;
  final String? errorMessage;
  final bool showDelete;
  final bool canSave;
  final bool isSaving;
  final VoidCallback onDelete;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                Icons.schedule,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  summary,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (validationError != null) ...[
          const SizedBox(height: 8),
          Text(
            validationError!,
            style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
          ),
        ],
        if (errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            errorMessage!,
            style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            if (showDelete) ...[
              IconButton(
                key: const Key('schedule_delete_button'),
                icon: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.error,
                ),
                onPressed: isSaving ? null : onDelete,
                tooltip: 'Delete schedule',
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton(
                key: const Key('schedule_save_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: canSave ? onSave : null,
                child: isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save Schedule'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
