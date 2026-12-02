import 'package:material_ui/material_ui.dart';

import '../../../../core/realtime/realtime_service.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../location_view_model.dart';
import 'location_connection_indicator.dart';

/// Card showing reverse-geocoded address, vehicle state, reported time,
/// coordinates, and manual refresh/collapse controls for [LocationPage].
class LocationInfoCard extends StatelessWidget {
  const LocationInfoCard({
    super.key,
    required this.vm,
    required this.connectionState,
    required this.isWide,
    required this.isCollapsed,
    required this.onRefresh,
    required this.onToggleCollapse,
  });

  final LocationViewModel vm;
  final RealtimeConnectionState connectionState;
  final bool isWide;
  final bool isCollapsed;
  final VoidCallback onRefresh;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      label: vm.semanticsLabel,
      child: Card(
        elevation: 4,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(isWide ? 16 : 20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      vm.headerTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (vm.location.isCurrent)
                    LocationConnectionIndicator(
                      connectionState: connectionState,
                    ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh location',
                    onPressed: onRefresh,
                  ),
                  if (!isWide)
                    IconButton(
                      icon: Icon(
                        isCollapsed
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                      ),
                      tooltip: isCollapsed ? 'Expand panel' : 'Collapse panel',
                      onPressed: onToggleCollapse,
                    ),
                ],
              ),
              if (!isCollapsed || isWide) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.place_rounded,
                      size: 20,
                      color: vm.location.isCurrent
                          ? theme.colorScheme.primary
                          : Colors.grey.shade600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        vm.displayAddress,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    StatusChip(
                      label: vm.vehicleStateLabel,
                      type: vm.vehicleStateType,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Tooltip(
                        message: vm.exactReportedTimeTooltip,
                        child: Text(
                          'Reported ${vm.relativeReportedTime}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Coordinates',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        vm.formattedCoordinates,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
