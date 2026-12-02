import 'package:material_ui/material_ui.dart';

class NotificationPaginationFooter extends StatelessWidget {
  const NotificationPaginationFooter({
    super.key,
    required this.isLoadingMore,
    required this.onRetry,
  });

  final bool isLoadingMore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoadingMore) {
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
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class NotificationDaySectionHeader extends StatelessWidget {
  const NotificationDaySectionHeader({
    super.key,
    required this.section,
    required this.isFirst,
  });

  final String section;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        top: isFirst ? 8 : 16,
        bottom: 8,
        left: 4,
        right: 4,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            section,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          if (isFirst)
            Text(
              'Swipe to mark read',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
