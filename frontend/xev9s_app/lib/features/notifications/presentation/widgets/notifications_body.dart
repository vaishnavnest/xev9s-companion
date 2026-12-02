import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/notification_navigation.dart';
import '../../application/notifications_provider.dart';
import '../../domain/app_notification.dart';
import '../notifications_view_model.dart';
import 'notifications_empty_view.dart';
import 'notifications_list_view.dart';

class NotificationsBody extends ConsumerWidget {
  const NotificationsBody({
    super.key,
    required this.state,
    required this.scrollController,
    required this.vehicleCount,
    required this.isSelectionMode,
    required this.selectedIds,
    required this.showNewChip,
    required this.now,
    required this.onJumpToTop,
    required this.onToggleSelected,
    required this.onToggleRead,
    required this.onDeleteSingle,
  });

  final NotificationsState state;
  final ScrollController scrollController;
  final int vehicleCount;
  final bool isSelectionMode;
  final Set<String> selectedIds;
  final bool showNewChip;
  final DateTime Function()? now;
  final VoidCallback onJumpToTop;
  final ValueChanged<String> onToggleSelected;
  final Future<void> Function(AppNotification item, {bool? forceRead})
  onToggleRead;
  final Future<void> Function(AppNotification item) onDeleteSingle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicleNames = ref.watch(vehicleNameLookupProvider);
    final emptyKind = resolveNotificationEmptyKind(
      items: state.items,
      filters: state.filters,
    );

    return Expanded(
      child: Stack(
        children: [
          if (emptyKind != NotificationEmptyKind.notEmpty)
            NotificationsEmptyView(
              emptyKind: emptyKind,
              onRefresh: () =>
                  ref.read(notificationsProvider.notifier).refresh(),
              onClearFilters: () =>
                  ref.read(notificationsProvider.notifier).clearFilters(),
            )
          else
            NotificationsListView(
              state: state,
              scrollController: scrollController,
              vehicleNames: vehicleNames,
              vehicleCount: vehicleCount,
              isSelectionMode: isSelectionMode,
              selectedIds: selectedIds,
              now: now,
              onToggleSelected: onToggleSelected,
              onToggleRead: onToggleRead,
              onDeleteSingle: onDeleteSingle,
            ),
          if (showNewChip)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: ActionChip(
                  key: const Key('new_notifications_chip'),
                  avatar: const Icon(Icons.arrow_upward, size: 16),
                  label: const Text('New notifications'),
                  onPressed: onJumpToTop,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
