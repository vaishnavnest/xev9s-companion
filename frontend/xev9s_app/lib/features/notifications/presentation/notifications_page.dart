import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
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
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = <String>{};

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

  Future<void> _handleToggleRead(
    AppNotification item, {
    bool? forceRead,
  }) async {
    final targetRead = forceRead ?? !item.read;
    if (item.read == targetRead) return;
    final notifier = ref.read(notificationsProvider.notifier);
    final ok = targetRead
        ? await notifier.markRead(item.notificationId)
        : await notifier.markUnread(item.notificationId);
    if (!ok && mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't update. Try again.")),
        );
    }
  }

  void _enterSelectionMode([String? initialId]) {
    setState(() {
      _isSelectionMode = true;
      _selectedIds.clear();
      if (initialId != null) {
        _selectedIds.add(initialId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (!_selectedIds.add(id)) {
        _selectedIds.remove(id);
      }
    });
  }

  void _toggleSelectAll(List<AppNotification> items) {
    setState(() {
      if (_selectedIds.length == items.length && items.isNotEmpty) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(items.map((n) => n.notificationId));
      }
    });
  }

  Future<void> _handleDeleteSingle(AppNotification item) async {
    final ok = await ref
        .read(notificationsProvider.notifier)
        .deleteNotification(item.notificationId);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok ? 'Notification deleted' : "Couldn't delete. Try again.",
          ),
        ),
      );
  }

  Future<void> _handleDeleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final confirmed = await ConfirmDialog.show(
      context,
      title: count == 1
          ? 'Delete notification?'
          : 'Delete $count notifications?',
      content: 'This action cannot be undone.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final deleted = await ref
        .read(notificationsProvider.notifier)
        .deleteSelected(_selectedIds.toList(growable: false));
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (deleted != null) {
      _exitSelectionMode();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              deleted == 1
                  ? 'Deleted 1 notification'
                  : 'Deleted $deleted notifications',
            ),
          ),
        );
    } else {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't delete. Try again.")),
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
                  _FilterHeader(
                    filters: state.filters,
                    showCurrentVehicleToggle: vehicles.length > 1,
                    canMarkAllRead: unreadCount > 0,
                    hasItems: state.items.isNotEmpty,
                    isSelectionMode: _isSelectionMode,
                    selectedCount: _selectedIds.length,
                    allSelected: state.items.isNotEmpty &&
                        _selectedIds.length == state.items.length,
                    onMarkAllRead: _handleMarkAllRead,
                    onEnterSelection: () => _enterSelectionMode(),
                    onExitSelection: _exitSelectionMode,
                    onToggleSelectAll: () => _toggleSelectAll(state.items),
                    onDeleteSelected: _handleDeleteSelected,
                    onChanged: (next) =>
                        ref.read(notificationsProvider.notifier).setFilters(next),
                    onClear: () =>
                        ref.read(notificationsProvider.notifier).clearFilters(),
                  ),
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
      child: ListView.builder(
        key: const PageStorageKey<String>('notifications_list_scroll'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: itemCount,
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
                Padding(
                  padding: EdgeInsets.only(
                    top: index == 0 ? 8 : 16,
                    bottom: 8,
                    left: 4,
                    right: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        section,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                      ),
                      if (index == 0)
                        Text(
                          'Swipe to mark read',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Dismissible(
                  key: ValueKey<String>('dismiss_${item.notificationId}'),
                  direction: item.read
                      ? DismissDirection.none
                      : DismissDirection.endToStart,
                  confirmDismiss: (_) async {
                    await _handleToggleRead(item, forceRead: true);
                    return false;
                  },
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.done_all,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  child: _NotificationCard(
                    item: item,
                    vm: vm,
                    selectionMode: _isSelectionMode,
                    isSelected: _selectedIds.contains(item.notificationId),
                    onTap: _isSelectionMode
                        ? () => _toggleSelected(item.notificationId)
                        : () => context.push(
                              '/notifications/${Uri.encodeComponent(item.notificationId)}',
                            ),
                    onOpenDeepLink: () => openNotification(ref, context, item),
                    onToggleRead: () => _handleToggleRead(item),
                    onDelete: () => _handleDeleteSingle(item),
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

class _FilterHeader extends StatelessWidget {
  const _FilterHeader({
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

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
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Unread only',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Transform.scale(
                          scale: 0.85,
                          child: Switch(
                            key: const Key('unread_only_switch'),
                            value: filters.unreadOnly,
                            onChanged: (v) =>
                                onChanged(filters.copyWith(unreadOnly: v)),
                          ),
                        ),
                      ],
                    ),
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
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Current vehicle',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Transform.scale(
                            scale: 0.85,
                            child: Switch(
                              key: const Key('current_vehicle_only_switch'),
                              value: filters.currentVehicleOnly,
                              onChanged: (v) => onChanged(
                                filters.copyWith(currentVehicleOnly: v),
                              ),
                            ),
                          ),
                        ],
                      ),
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
                _CategoryPill(
                  key: const Key('category_chip_ALL'),
                  label: 'All',
                  selected: filters.category == null,
                  onSelected: () =>
                      onChanged(filters.copyWith(clearCategory: true)),
                ),
                for (final cat in _categories)
                  _CategoryPill(
                    key: Key('category_chip_${cat.wireValue}'),
                    label: notificationCategoryLabel(cat),
                    selected: filters.category == cat,
                    onSelected: () => onChanged(filters.copyWith(category: cat)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (isSelectionMode)
            Row(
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
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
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
            )
          else
            Row(
              children: [
                if (filters.hasActiveFilters)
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
            ),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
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

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.vm,
    required this.selectionMode,
    required this.isSelected,
    required this.onTap,
    required this.onOpenDeepLink,
    required this.onToggleRead,
    required this.onDelete,
  });

  final AppNotification item;
  final NotificationItemViewModel vm;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onOpenDeepLink;
  final VoidCallback onToggleRead;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final severityColor = notificationSeverityColor(vm.severity, colorScheme);
    final textColor =
        vm.isQuieter ? colorScheme.onSurfaceVariant : colorScheme.onSurface;
    final actionLabel = openDestinationLabel(item);
    final hasDeepLink = resolveDeepLink(item) != null && actionLabel != null;

    final borderColor = vm.isUnread
        ? severityColor.withValues(alpha: 0.35)
        : colorScheme.outlineVariant.withValues(alpha: 0.5);

    return Semantics(
      label: vm.semanticsLabel,
      button: true,
      child: Material(
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor),
        ),
        child: InkWell(
          key: Key('notification_item_${vm.notificationId}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onToggleRead,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (selectionMode) ...[
                      Checkbox(
                        key: Key('select_checkbox_${vm.notificationId}'),
                        value: isSelected,
                        onChanged: (_) => onTap(),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: severityColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            notificationIconOf(item.type),
                            color: severityColor,
                            size: 22,
                          ),
                        ),
                        if (vm.isUnread)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              key: Key('unread_dot_${vm.notificationId}'),
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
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
                                        : FontWeight.w600,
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
                          Text(
                            vm.showVehicleName && vm.vehicleName != null
                                ? '${vm.categoryLabel} · ${vm.vehicleName}'
                                : '${vm.categoryLabel} · ${vm.typeLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const SizedBox(width: 56),
                    if (hasDeepLink && vm.severity == NotificationSeverity.warning)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.error,
                          foregroundColor: colorScheme.onError,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: selectionMode ? onTap : onOpenDeepLink,
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(actionLabel),
                      )
                    else if (hasDeepLink)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: selectionMode ? onTap : onOpenDeepLink,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(actionLabel),
                            const SizedBox(width: 2),
                            const Icon(Icons.chevron_right, size: 18),
                          ],
                        ),
                      ),
                    const Spacer(),
                    PopupMenuButton<String>(
                      key: Key('notification_menu_${vm.notificationId}'),
                      tooltip: 'Notification actions',
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      onSelected: (value) {
                        if (value == 'toggle_read') {
                          onToggleRead();
                        } else if (value == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem<String>(
                          value: 'toggle_read',
                          child: Text(
                            vm.isUnread ? 'Mark as read' : 'Mark as unread',
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Delete',
                                style: TextStyle(color: colorScheme.error),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
