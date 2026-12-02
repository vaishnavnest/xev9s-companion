import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../../domain/charging_session.dart';
import '../charging_display_helpers.dart';

/// Summary card displaying status, timestamps, duration, battery transition,
/// target percentage, power metrics, and optional interruption reason.
class ChargingSessionDetailCard extends StatelessWidget {
  const ChargingSessionDetailCard({super.key, required this.session});

  final ChargingSession session;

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

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            _DetailRow(
              label: 'Status',
              trailing: StatusChip(
                label: ChargingDisplayHelpers.stateLabel(session.status),
                type: chipType,
              ),
            ),
            const Divider(),
            _DetailRow(
              label: 'Started',
              value: Formatters.formatDateTime(session.startedAt),
            ),
            const Divider(),
            _DetailRow(
              label: 'Ended',
              value: session.endedAt != null
                  ? Formatters.formatDateTime(session.endedAt!)
                  : 'In progress',
            ),
            const Divider(),
            _DetailRow(
              label: 'Duration',
              value: ChargingDisplayHelpers.formatDuration(
                session.durationSeconds,
              ),
            ),
            const Divider(),
            _DetailRow(
              label: 'Start Battery',
              value: ChargingDisplayHelpers.formatBattery(
                session.startBatteryPercent,
              ),
            ),
            const Divider(),
            _DetailRow(
              label: 'End Battery',
              value: ChargingDisplayHelpers.formatBattery(
                session.endBatteryPercent,
              ),
            ),
            const Divider(),
            _DetailRow(
              label: 'Target',
              value: session.targetPercent != null
                  ? '${session.targetPercent}%'
                  : '-',
            ),
            const Divider(),
            _DetailRow(
              label: 'Average Power',
              value: ChargingDisplayHelpers.formatPower(session.avgPowerKw),
            ),
            const Divider(),
            _DetailRow(
              label: 'Max Power',
              value: ChargingDisplayHelpers.formatPower(session.maxPowerKw),
            ),
            if (session.interruptionReason != null) ...[
              const Divider(),
              _DetailRow(
                label: 'Interruption Reason',
                value: session.interruptionReason!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, this.value, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child:
                trailing ??
                Text(
                  value ?? '-',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}
