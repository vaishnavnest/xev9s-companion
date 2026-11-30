import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../application/notification_navigation.dart';
import '../application/notifications_provider.dart';
import '../application/unread_count_provider.dart';
import '../domain/app_notification.dart';
import '../domain/notification_enums.dart';
import '../domain/notification_helpers.dart';
import 'notification_icons.dart';
import 'notifications_view_model.dart';

/// Paginated notifications center screen (/notifications) (UC-08).
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key, this.now});

  final DateTime Function()? now;

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final ScrollController _scrollController = ScrollController();
  bool _showNewChip = false;
  int _lastLiveInsertCount = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    if (offset <= 40 && _showNewChip) {
      setState(() => _showNewChip = false);
    }
    final maxScroll = _scrollController.position.maxScrollExtent;
    if (offset >= maxScroll - 200) {
      ref.read(notificationsProvider.notifier).loadMore();
    }
  }

  Future<void> _jumpToTop() async {
    setState(() => _showNewChip = false);
    if (_scrollController.hasClients) {
      await _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _handleMarkAllRead() async {
    final count = await ref.read(notificationsProvider.notifier).markAllRead();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    if (count != null) {
      final text = count == 1
          ? 'Marked 1 notification as read'
          : 'Marked $count notifications as read';
      messenger.showSnackBar(SnackBar(content: Text(text)));
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: const Text("Couldn't mark all as read. Try again."),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: _handleMarkAllRead,
          ),
        ),
      );
    }
  }

  Future<void> _handleToggleRead(AppNotification item) async {
    final notifier = ref.read(notificationsProvider.notifier);
    final ok = item.read
        ? await notifier.markUnread(item.notificationId)
        : await notifier.markRead(item.notificationId);
    if (!ok && mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't update. Try again.")),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadCountProvider);
    final vehicles = ref.watch(vehiclesControllerProvider).asData?.value ?? [];
    final vehicleNames = ref.watch(vehicleNameLookupProvider);

    ref.listen<AsyncValue<NotificationsState>>(notificationsProvider,
        (prev, next) {
      final nextCount = next.asData?.value.liveInsertCount ?? 0;
      if (nextCount > _lastLiveInsertCount) {
        _lastLiveInsertCount = nextCount;
        if (_scrollController.hasClients && _scrollController.offset > 40) {
          if (mounted && !_showNewChip) {
            setState(() => _showNewChip = true);
          }
        }
      }
    });

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: AsyncValueView<NotificationsState>(
            value: notificationsAsync,
            onRetry: () =>
                ref.read(notificationsProvider.notifier).loadFirstPage(),
            data: (state) {
              return Column(
                children: [
                  _FilterBar(
                    filters: state.filters,
                    showCurrentVehicleToggle: vehicles.length > 1,
                    canMarkAllRead: unreadCount > 0,
                    onMarkAllRead: _handleMarkAllRead,
                    onChanged: (next) =>
                        ref.read(notificationsProvider.notifier).setFilters(next),
                    onClear: () =>
                        ref.read(notificationsProvider.notifier).clearFilters(),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: Stack(
                      children: [
                        _buildListOrEmpty(
                          context,
                          state,
                          vehicleNames,
                          vehicles.length,
                        ),
                        if (_showNewChip)
                          Positioned(
                            top: 8,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: ActionChip(
                                key: const Key('new_notifications_chip'),
                                avatar: const Icon(Icons.arrow_upward, size: 16),
                                label: const Text('New notifications'),
                                onPressed: _jumpToTop,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildListOrEmpty(
    BuildContext context,
    NotificationsState state,
    Map<String, String> vehicleNames,
    int vehicleCount,
  ) {
    final emptyKind = resolveNotificationEmptyKind(
      items: state.items,
      filters: state.filters,
    );

    if (emptyKind != NotificationEmptyKind.notEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            switch (emptyKind) {
              NotificationEmptyKind.none => const EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'No notifications yet',
                  message:
                      'Vehicle alerts, charging updates, and trip summaries will appear here.',
                ),
              NotificationEmptyKind.unreadOnly => const EmptyState(
                  icon: Icons.mark_email_read_outlined,
                  title: "You're all caught up",
                  message: 'No unread notifications right now.',
                ),
              NotificationEmptyKind.filtered => EmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'No notifications match these filters',
                  message: 'Try clearing or adjusting your active filters.',
                  actionLabel: 'Clear filters',
                  onAction: () =>
                      ref.read(notificationsProvider.notifier).clearFilters(),
                ),
              NotificationEmptyKind.notEmpty => const SizedBox.shrink(),
            },
          ],
        ),
      );
    }

    final showBottomRow = state.isLoadingMore || state.error != null;
    final itemCount = state.items.length + (showBottomRow ? 1 : 0);
    final currentTime = widget.now?.call();

    return RefreshIndicator(
      onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
      child: ListView.separated(
        key: const PageStorageKey<String>('notifications_list_scroll'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            if (state.isLoadingMore) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Could not load more notifications.'),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('notifications_page_retry'),
                    onPressed: () =>
                        ref.read(notificationsProvider.notifier).loadMore(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          final item = state.items[index];
          final vm = NotificationItemViewModel.fromNotification(
            item,
            vehicleNames: vehicleNames,
            vehicleCount: vehicleCount,
            now: currentTime,
          );

          return _NotificationTile(
            item: item,
            vm: vm,
            onTap: () => openNotification(ref, context, item),
            onToggleRead: () => _handleToggleRead(item),
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.filters,
    required this.showCurrentVehicleToggle,
    required this.canMarkAllRead,
    required this.onMarkAllRead,
    required this.onChanged,
    required this.onClear,
  });

  final NotificationsFilters filters;
  final bool showCurrentVehicleToggle;
  final bool canMarkAllRead;
  final VoidCallback onMarkAllRead;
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Unread only'),
                    const SizedBox(width: 4),
                    Switch(
                      key: const Key('unread_only_switch'),
                      value: filters.unreadOnly,
                      onChanged: (v) =>
                          onChanged(filters.copyWith(unreadOnly: v)),
                    ),
                  ],
                ),
              ),
              if (showCurrentVehicleToggle)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Current vehicle only'),
                      const SizedBox(width: 4),
                      Switch(
                        key: const Key('current_vehicle_only_switch'),
                        value: filters.currentVehicleOnly,
                        onChanged: (v) =>
                            onChanged(filters.copyWith(currentVehicleOnly: v)),
                      ),
                    ],
                  ),
                ),
              if (filters.hasActiveFilters)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: TextButton(
                    key: const Key('clear_filters_button'),
                    onPressed: onClear,
                    child: const Text('Clear filters'),
                  ),
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: TextButton.icon(
                  key: const Key('mark_all_read_button'),
                  onPressed: canMarkAllRead ? onMarkAllRead : null,
                  icon: const Icon(Icons.done_all),
                  label: const Text('Mark all as read'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: const Key('category_chip_ALL'),
                    label: const Text('All'),
                    selected: filters.category == null,
                    onSelected: (_) =>
                        onChanged(filters.copyWith(clearCategory: true)),
                  ),
                ),
                for (final cat in _categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('category_chip_${cat.wireValue}'),
                      label: Text(notificationCategoryLabel(cat)),
                      selected: filters.category == cat,
                      onSelected: (_) =>
                          onChanged(filters.copyWith(category: cat)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.vm,
    required this.onTap,
    required this.onToggleRead,
  });

  final AppNotification item;
  final NotificationItemViewModel vm;
  final VoidCallback onTap;
  final VoidCallback onToggleRead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final severityColor = notificationSeverityColor(vm.severity, colorScheme);
    final textColor =
        vm.isQuieter ? colorScheme.onSurfaceVariant : colorScheme.onSurface;

    return Semantics(
      label: vm.semanticsLabel,
      button: true,
      child: InkWell(
        key: Key('notification_item_${vm.notificationId}'),
        onTap: onTap,
        onLongPress: onToggleRead,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: severityColor.withValues(alpha: 0.14),
                      child: Icon(
                        notificationIconOf(item.type),
                        color: severityColor,
                        size: 20,
                      ),
                    ),
                    if (vm.isUnread)
                      Positioned(
                        right: -1,
                        top: -1,
                        child: Container(
                          key: Key('unread_dot_${vm.notificationId}'),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.surface,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            vm.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: vm.isUnread
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: textColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: vm.exactTime,
                          child: Text(
                            vm.relativeTime,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vm.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${vm.categoryLabel} · ${vm.typeLabel}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (vm.showVehicleName && vm.vehicleName != null)
                          Text(
                            '· ${vm.vehicleName}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: Key('notification_menu_${vm.notificationId}'),
                tooltip: 'Notification actions',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onSelected: (_) => onToggleRead(),
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    value: 'toggle_read',
                    child: Text(
                      vm.isUnread ? 'Mark as read' : 'Mark as unread',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
