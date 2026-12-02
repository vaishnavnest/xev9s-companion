import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/realtime/realtime_service.dart';

/// Compact indicator showing the active telemetry connection mode or live
/// realtime connection status.
class LocationConnectionIndicator extends StatelessWidget {
  const LocationConnectionIndicator({super.key, required this.connectionState});

  final RealtimeConnectionState connectionState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (AppConfig.realtimeMode == RealtimeMode.polling) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sync_rounded, size: 14, color: Colors.blueGrey),
          const SizedBox(width: 4),
          Text(
            'Polling',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.blueGrey),
          ),
        ],
      );
    }

    final (dotColor, label, textStyle) = switch (connectionState) {
      RealtimeConnectionState.connected => (
        Colors.green,
        'Live',
        theme.textTheme.bodySmall?.copyWith(
          color: Colors.green.shade800,
          fontWeight: FontWeight.w600,
        ),
      ),
      RealtimeConnectionState.connecting ||
      RealtimeConnectionState.reconnecting => (
        Colors.amber.shade700,
        'Connecting...',
        theme.textTheme.bodySmall?.copyWith(
          color: Colors.amber.shade900,
          fontWeight: FontWeight.w600,
        ),
      ),
      RealtimeConnectionState.disconnected => (
        Colors.grey.shade400,
        'Offline',
        theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
      ),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: textStyle),
      ],
    );
  }
}

/// Subtle banner displayed when retained location data is shown after a
/// background refresh failure.
class LocationRefreshErrorBanner extends StatelessWidget {
  const LocationRefreshErrorBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.red.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: Colors.red.shade900,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "Couldn't refresh location",
              style: TextStyle(
                color: Colors.red.shade900,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
