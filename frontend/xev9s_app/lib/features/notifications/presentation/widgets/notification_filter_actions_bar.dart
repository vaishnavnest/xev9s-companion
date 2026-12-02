import 'package:material_ui/material_ui.dart';

class NotificationFilterActionsBar extends StatelessWidget {
  const NotificationFilterActionsBar({
    super.key,
    required this.hasActiveFilters,
    required this.canMarkAllRead,
    required this.hasItems,
    required this.isSelectionMode,
    required this.selectedCount,
    required this.allSelected,
    required this.onMarkAllRead,
    required this.onEnterSelection,
    required this.onExitSelection,
    required this.onToggleSelectAll,
    required this.onDeleteSelected,
    required this.onClear,
  });

  final bool hasActiveFilters;
  final bool canMarkAllRead;
  final bool hasItems;
  final bool isSelectionMode;
  final int selectedCount;
  final bool allSelected;
  final VoidCallback onMarkAllRead;
  final VoidCallback onEnterSelection;
  final VoidCallback onExitSelection;
  final VoidCallback onToggleSelectAll;
  final VoidCallback onDeleteSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (isSelectionMode) {
      return Row(
        children: [
          Text(
            '$selectedCount selected',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          TextButton(
            key: const Key('select_all_notifications_button'),
            onPressed: hasItems ? onToggleSelectAll : null,
            child: Text(allSelected ? 'Deselect all' : 'Select all'),
          ),
          const Spacer(),
          TextButton.icon(
            key: const Key('delete_selected_button'),
            style: TextButton.styleFrom(foregroundColor: colorScheme.error),
            onPressed: selectedCount > 0 ? onDeleteSelected : null,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text('Delete ($selectedCount)'),
          ),
          TextButton(
            key: const Key('cancel_selection_button'),
            onPressed: onExitSelection,
            child: const Text('Cancel'),
          ),
        ],
      );
    }

    return Row(
      children: [
        if (hasActiveFilters)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: TextButton(
              key: const Key('clear_filters_button'),
              onPressed: onClear,
              child: const Text('Clear filters'),
            ),
          ),
        const Spacer(),
        if (hasItems)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: TextButton.icon(
              key: const Key('select_notifications_button'),
              onPressed: onEnterSelection,
              icon: const Icon(Icons.checklist_rounded, size: 18),
              label: const Text('Select'),
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextButton.icon(
            key: const Key('mark_all_read_button'),
            onPressed: canMarkAllRead ? onMarkAllRead : null,
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Mark all as read'),
          ),
        ),
      ],
    );
  }
}
