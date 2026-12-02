import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/async_value_view.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../application/notifications_provider.dart';
import '../application/unread_count_provider.dart';
import '../domain/app_notification.dart';
import 'notifications_actions.dart';
import 'widgets/notification_filter_header.dart';
import 'widgets/notifications_body.dart';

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
    if (offset <= 40 && _showNewChip) setState(() => _showNewChip = false);
    if (offset >= _scrollController.position.maxScrollExtent - 200) {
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

  void _setSelectionMode(bool active) {
    setState(() {
      _isSelectionMode = active;
      _selectedIds.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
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

  Future<void> _handleMarkAllRead() => markAllNotificationsRead(
    ref: ref,
    context: context,
    isMounted: () => mounted,
    onRetry: _handleMarkAllRead,
  );

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadCountProvider);
    final vehicles = ref.watch(vehiclesControllerProvider).asData?.value ?? [];

    ref.listen<AsyncValue<NotificationsState>>(notificationsProvider, (
      prev,
      next,
    ) {
      final nextCount = next.asData?.value.liveInsertCount ?? 0;
      if (nextCount > _lastLiveInsertCount) {
        _lastLiveInsertCount = nextCount;
        if (_scrollController.hasClients && _scrollController.offset > 40) {
          if (mounted && !_showNewChip) setState(() => _showNewChip = true);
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
            data: (state) => Column(
              children: [
                NotificationFilterHeader(
                  filters: state.filters,
                  showCurrentVehicleToggle: vehicles.length > 1,
                  canMarkAllRead: unreadCount > 0,
                  hasItems: state.items.isNotEmpty,
                  isSelectionMode: _isSelectionMode,
                  selectedCount: _selectedIds.length,
                  allSelected:
                      state.items.isNotEmpty &&
                      _selectedIds.length == state.items.length,
                  onMarkAllRead: _handleMarkAllRead,
                  onEnterSelection: () => _setSelectionMode(true),
                  onExitSelection: () => _setSelectionMode(false),
                  onToggleSelectAll: () => _toggleSelectAll(state.items),
                  onDeleteSelected: () => deleteSelectedNotifications(
                    ref: ref,
                    context: context,
                    isMounted: () => mounted,
                    selectedIds: _selectedIds,
                    onDeleted: () => _setSelectionMode(false),
                  ),
                  onChanged: (next) =>
                      ref.read(notificationsProvider.notifier).setFilters(next),
                  onClear: () =>
                      ref.read(notificationsProvider.notifier).clearFilters(),
                ),
                NotificationsBody(
                  state: state,
                  scrollController: _scrollController,
                  vehicleCount: vehicles.length,
                  isSelectionMode: _isSelectionMode,
                  selectedIds: _selectedIds,
                  showNewChip: _showNewChip,
                  now: widget.now,
                  onJumpToTop: _jumpToTop,
                  onToggleSelected: _toggleSelected,
                  onToggleRead: (item, {forceRead}) => toggleNotificationRead(
                    ref: ref,
                    context: context,
                    isMounted: () => mounted,
                    item: item,
                    forceRead: forceRead,
                  ),
                  onDeleteSingle: (item) => deleteSingleNotification(
                    ref: ref,
                    context: context,
                    isMounted: () => mounted,
                    item: item,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
