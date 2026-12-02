import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/notification_navigation.dart';
import '../../application/notifications_provider.dart';
import '../../domain/app_notification.dart';
import '../notifications_view_model.dart';
import 'notification_card.dart';
import 'notification_list_sections.dart';

class NotificationsListView extends ConsumerWidget {
  const NotificationsListView({
    super.key,
    required this.state,
    required this.scrollController,
    required this.vehicleNames,
    required this.vehicleCount,
    required this.isSelectionMode,
    required this.selectedIds,
    required this.now,
    required this.onToggleSelected,
    required this.onToggleRead,
    required this.onDeleteSingle,
  });

  final NotificationsState state;
  final ScrollController scrollController;
  final Map<String, String> vehicleNames;
  final int vehicleCount;
  final bool isSelectionMode;
  final Set<String> selectedIds;
  final DateTime Function()? now;
  final ValueChanged<String> onToggleSelected;
  final Future<void> Function(AppNotification item, {bool? forceRead})
  onToggleRead;
  final Future<void> Function(AppNotification item) onDeleteSingle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showBottomRow = state.isLoadingMore || state.error != null;
    final itemCount = state.items.length + (showBottomRow ? 1 : 0);
    final currentTime = now?.call();

    return RefreshIndicator(
      onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
      child: ListView.builder(
        key: const PageStorageKey<String>('notifications_list_scroll'),
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return NotificationPaginationFooter(
              isLoadingMore: state.isLoadingMore,
              onRetry: () =>
                  ref.read(notificationsProvider.notifier).loadMore(),
            );
          }

          final item = state.items[index];
          final section = notificationDaySection(
            item.occurredAt,
            now: currentTime,
          );
          final prevSection = index > 0
              ? notificationDaySection(
                  state.items[index - 1].occurredAt,
                  now: currentTime,
                )
              : null;
          final showSectionHeader = index == 0 || section != prevSection;

          final vm = NotificationItemViewModel.fromNotification(
            item,
            vehicleNames: vehicleNames,
            vehicleCount: vehicleCount,
            now: currentTime,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showSectionHeader)
                NotificationDaySectionHeader(
                  section: section,
                  isFirst: index == 0,
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Dismissible(
                  key: ValueKey<String>('dismiss_${item.notificationId}'),
                  direction: item.read
                      ? DismissDirection.none
                      : DismissDirection.endToStart,
                  confirmDismiss: (_) async {
                    await onToggleRead(item, forceRead: true);
                    return false;
                  },
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.done_all,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  child: NotificationCard(
                    item: item,
                    vm: vm,
                    selectionMode: isSelectionMode,
                    isSelected: selectedIds.contains(item.notificationId),
                    onTap: isSelectionMode
                        ? () => onToggleSelected(item.notificationId)
                        : () => context.push(
                            '/notifications/${Uri.encodeComponent(item.notificationId)}',
                          ),
                    onOpenDeepLink: () => openNotification(ref, context, item),
                    onToggleRead: () => onToggleRead(item),
                    onDelete: () => onDeleteSingle(item),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
