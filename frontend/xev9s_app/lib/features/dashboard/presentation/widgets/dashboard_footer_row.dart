import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/realtime/realtime_service.dart';
import '../dashboard_view_model.dart';

class DashboardFooterRow extends StatelessWidget {
  const DashboardFooterRow({
    super.key,
    required this.vm,
    required this.connectionState,
  });

  final DashboardViewModel vm;
  final RealtimeConnectionState connectionState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final connectionBadge = switch (AppConfig.realtimeMode) {
      RealtimeMode.polling => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sync_rounded, size: 14, color: Colors.blueGrey),
          const SizedBox(width: 4),
          Text(
            'Polling (${AppConfig.pollIntervalSeconds}s)',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.blueGrey),
          ),
        ],
      ),
      RealtimeMode.ws => switch (connectionState) {
        RealtimeConnectionState.connected => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Live',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.green.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        RealtimeConnectionState.connecting => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 6),
            Text(
              'Connecting...',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
            ),
          ],
        ),
        RealtimeConnectionState.reconnecting => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Colors.amber.shade700,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Reconnecting...',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.amber.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        RealtimeConnectionState.disconnected => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Offline',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
            ),
          ],
        ),
      },
    };

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Tooltip(
          message: vm.exactLastUpdated,
          child: Text(
            'Updated ${vm.relativeLastUpdated}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        connectionBadge,
      ],
    );
  }
}
