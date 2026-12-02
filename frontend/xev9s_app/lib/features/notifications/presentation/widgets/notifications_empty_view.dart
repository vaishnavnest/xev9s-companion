import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/empty_state.dart';
import '../notifications_view_model.dart';

class NotificationsEmptyView extends StatelessWidget {
  const NotificationsEmptyView({
    super.key,
    required this.emptyKind,
    required this.onRefresh,
    required this.onClearFilters,
  });

  final NotificationEmptyKind emptyKind;
  final Future<void> Function() onRefresh;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 48),
          switch (emptyKind) {
            NotificationEmptyKind.none => const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'No notifications yet',
              message: 'Vehicle alerts, charging updates, and trip summaries will appear here.',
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
              onAction: onClearFilters,
            ),
            NotificationEmptyKind.notEmpty => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }
}
