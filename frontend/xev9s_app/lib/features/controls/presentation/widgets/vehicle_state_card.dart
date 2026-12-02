import 'package:material_ui/material_ui.dart' hide LockState;

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../controls_view_model.dart';
import 'state_metric_tile.dart';

class VehicleStateCard extends StatelessWidget {
  const VehicleStateCard({
    super.key,
    required this.status,
    required this.isLockUpdating,
    required this.isClimateUpdating,
  });

  final VehicleStatus status;
  final bool isLockUpdating;
  final bool isClimateUpdating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lockLabel = ControlsViewModel.lockStateLabel(status.lockState);
    final climateLabel = ControlsViewModel.climateStateLabel(
      status.preconditioningState,
    );

    final isLocked = status.lockState == LockState.locked;
    final isClimateOn =
        status.preconditioningState == PreconditioningState.active;
    final isOffline =
        status.connectivity == VehicleConnectivity.offline ||
        status.vehicleState == VehicleState.offline;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isOffline
                            ? AppTheme.errorColor
                            : AppTheme.successColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'VEHICLE STATE',
                      style: theme.textTheme.labelMedium?.copyWith(
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                StatusChip(
                  label: isOffline ? 'Offline' : 'Online',
                  type: isOffline
                      ? ChipStatusType.error
                      : ChipStatusType.success,
                  icon: isOffline ? Icons.cloud_off : Icons.cloud_done,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: StateMetricTile(
                    title: 'DOORS',
                    value: lockLabel,
                    valueKey: const Key('displayed-lock-state'),
                    icon: isLocked
                        ? Icons.lock_rounded
                        : Icons.lock_open_rounded,
                    isHighlighted: isLocked,
                    isUpdating: isLockUpdating,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StateMetricTile(
                    title: 'CLIMATE',
                    value: climateLabel,
                    valueKey: const Key('displayed-climate-state'),
                    icon: Icons.ac_unit_rounded,
                    isHighlighted: isClimateOn,
                    isUpdating: isClimateUpdating,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
