import 'package:material_ui/material_ui.dart';

import '../../application/notifications_provider.dart';
import '../../domain/notification_enums.dart';
import '../../domain/notification_helpers.dart';
import 'notification_category_pill.dart';
import 'notification_filter_actions_bar.dart';

class NotificationFilterHeader extends StatelessWidget {
  const NotificationFilterHeader({
    super.key,
    required this.filters,
    required this.showCurrentVehicleToggle,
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
    required this.onChanged,
    required this.onClear,
  });

  final NotificationsFilters filters;
  final bool showCurrentVehicleToggle;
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
  final ValueChanged<NotificationsFilters> onChanged;
  final VoidCallback onClear;

  static const List<NotificationCategory> _categories = [
    NotificationCategory.battery,
    NotificationCategory.charging,
    NotificationCategory.vehicle,
    NotificationCategory.remoteOperation,
    NotificationCategory.connectivity,
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _FilterSwitchTile(
                    switchKey: const Key('unread_only_switch'),
                    label: 'Unread only',
                    value: filters.unreadOnly,
                    onChanged: (v) =>
                        onChanged(filters.copyWith(unreadOnly: v)),
                  ),
                ),
                if (showCurrentVehicleToggle) ...[
                  Container(
                    width: 1,
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                  Expanded(
                    child: _FilterSwitchTile(
                      switchKey: const Key('current_vehicle_only_switch'),
                      label: 'Current vehicle',
                      value: filters.currentVehicleOnly,
                      onChanged: (v) =>
                          onChanged(filters.copyWith(currentVehicleOnly: v)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                NotificationCategoryPill(
                  key: const Key('category_chip_ALL'),
                  label: 'All',
                  selected: filters.category == null,
                  onSelected: () =>
                      onChanged(filters.copyWith(clearCategory: true)),
                ),
                for (final cat in _categories)
                  NotificationCategoryPill(
                    key: Key('category_chip_${cat.wireValue}'),
                    label: notificationCategoryLabel(cat),
                    selected: filters.category == cat,
                    onSelected: () =>
                        onChanged(filters.copyWith(category: cat)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          NotificationFilterActionsBar(
            hasActiveFilters: filters.hasActiveFilters,
            canMarkAllRead: canMarkAllRead,
            hasItems: hasItems,
            isSelectionMode: isSelectionMode,
            selectedCount: selectedCount,
            allSelected: allSelected,
            onMarkAllRead: onMarkAllRead,
            onEnterSelection: onEnterSelection,
            onExitSelection: onExitSelection,
            onToggleSelectAll: onToggleSelectAll,
            onDeleteSelected: onDeleteSelected,
            onClear: onClear,
          ),
        ],
      ),
    );
  }
}

class _FilterSwitchTile extends StatelessWidget {
  const _FilterSwitchTile({
    required this.switchKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch(key: switchKey, value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}
