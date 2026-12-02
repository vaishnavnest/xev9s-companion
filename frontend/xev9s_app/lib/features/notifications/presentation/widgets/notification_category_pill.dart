import 'package:material_ui/material_ui.dart';

class NotificationCategoryPill extends StatelessWidget {
  const NotificationCategoryPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 16, color: colorScheme.onPrimary),
              const SizedBox(width: 4),
            ],
            Text(label),
          ],
        ),
        selected: selected,
        showCheckmark: false,
        selectedColor: colorScheme.primary,
        backgroundColor: colorScheme.surface,
        labelStyle: theme.textTheme.labelLarge?.copyWith(
          color: selected ? colorScheme.onPrimary : colorScheme.onSurface,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        onSelected: (_) => onSelected(),
      ),
    );
  }
}
