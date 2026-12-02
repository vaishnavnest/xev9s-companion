import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../../domain/charging_session.dart';
import '../charging_display_helpers.dart';

/// Card summarizing a single [ChargingSession] in [ChargingSessionsPage].
class ChargingSessionCard extends StatelessWidget {
  const ChargingSessionCard({
    super.key,
    required this.session,
    required this.onTap,
  });

  final ChargingSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipType = switch (session.status) {
      ChargingState.completed => ChipStatusType.success,
      ChargingState.charging => ChipStatusType.success,
      ChargingState.interrupted => ChipStatusType.error,
      ChargingState.paused => ChipStatusType.warning,
      _ => ChipStatusType.info,
    };

    final transition = ChargingDisplayHelpers.formatBatteryTransition(
      session.startBatteryPercent,
      session.endBatteryPercent,
    );

    return Card(
      key: Key('session_item_${session.sessionId}'),
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    Formatters.formatDateTime(session.startedAt),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      if (session.isActive) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'In progress',
                            style: TextStyle(
                              color: Colors.blue.shade800,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      StatusChip(
                        label: ChargingDisplayHelpers.stateLabel(
                          session.status,
                        ),
                        type: chipType,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _SessionMetricColumn(
                    label: 'Battery',
                    value: transition,
                    crossAxisAlignment: CrossAxisAlignment.start,
                  ),
                  _SessionMetricColumn(
                    label: 'Duration',
                    value: ChargingDisplayHelpers.formatDuration(
                      session.durationSeconds,
                    ),
                    crossAxisAlignment: CrossAxisAlignment.end,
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

class _SessionMetricColumn extends StatelessWidget {
  const _SessionMetricColumn({
    required this.label,
    required this.value,
    required this.crossAxisAlignment,
  });

  final String label;
  final String value;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
