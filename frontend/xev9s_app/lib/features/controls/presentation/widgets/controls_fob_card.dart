import 'package:material_ui/material_ui.dart' hide LockState;

import '../../../vehicles/domain/vehicle_status.dart';
import '../../domain/command_type.dart';
import '../../domain/control_availability.dart';
import 'fob_hints_section.dart';
import 'fob_indicators.dart';
import 'rocker_switch_pair.dart';

class ControlsFobCard extends StatelessWidget {
  const ControlsFobCard({
    super.key,
    required this.status,
    required this.availability,
    required this.isOffline,
    required this.isCommandActive,
    required this.onAction,
  });

  final VehicleStatus status;
  final ControlAvailability availability;
  final bool isOffline;
  final bool isCommandActive;
  final ValueChanged<CommandType> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocked = status.lockState == LockState.locked;
    final isClimateOn =
        status.preconditioningState == PreconditioningState.active;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.1),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'FOB-433Mhz',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  'Controls',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'SIGNAL',
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.8,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      PulsingSignalDot(
                        isOffline: isOffline,
                        isTransmitting: isCommandActive,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.55,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: RockerSwitchPair(
                      activeTop: isLocked,
                      topKey: const Key('control-lock'),
                      topIcon: Icons.lock_rounded,
                      topLabel: 'Lock',
                      topSemantics: 'Lock vehicle',
                      onTopPressed: availability.canLock && !isCommandActive
                          ? () => onAction(CommandType.lock)
                          : null,
                      bottomKey: const Key('control-unlock'),
                      bottomIcon: Icons.lock_open_rounded,
                      bottomLabel: 'Unlock',
                      bottomSemantics: 'Unlock vehicle',
                      onBottomPressed:
                          availability.canUnlock && !isCommandActive
                          ? () => onAction(CommandType.unlock)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: RockerSwitchPair(
                      activeTop: isClimateOn,
                      topKey: const Key('control-climate-start'),
                      topIcon: Icons.power_settings_new_rounded,
                      topLabel: 'Start climate',
                      topSemantics: 'Start climate control',
                      onTopPressed:
                          availability.canStartClimate && !isCommandActive
                          ? () => onAction(CommandType.startPreconditioning)
                          : null,
                      bottomKey: const Key('control-climate-stop'),
                      bottomIcon: Icons.stop_circle_outlined,
                      bottomLabel: 'Stop climate',
                      bottomSemantics: 'Stop climate control',
                      onBottomPressed:
                          availability.canStopClimate && !isCommandActive
                          ? () => onAction(CommandType.stopPreconditioning)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FobIndicatorBars(isTransmitting: isCommandActive),
            FobHintsSection(availability: availability),
          ],
        ),
      ),
    );
  }
}
