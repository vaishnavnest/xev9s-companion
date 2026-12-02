import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../../../vehicles/domain/vehicle_summary.dart';
import 'profile_section_widgets.dart';

class ProfileVehicleRow extends StatelessWidget {
  const ProfileVehicleRow({
    super.key,
    required this.vehicle,
    required this.isSelected,
    required this.onTap,
  });

  final VehicleSummary vehicle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${vehicle.displayName}, ${vehicle.model}, ${vehicle.identifier}',
      child: InkWell(
        key: Key('profile_vehicle_row_${vehicle.vehicleId}'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.28)
                : colors.surfaceContainerLow,
            border: Border.all(
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            vehicle.displayName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 8),
                          ProfilePillBadge(
                            label: 'ACTIVE',
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${vehicle.model} • ${vehicle.identifier}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusChip(
                          label: vehicle.isAssociated
                              ? 'Associated'
                              : 'Pending',
                          type: vehicle.isAssociated
                              ? ChipStatusType.success
                              : ChipStatusType.warning,
                        ),
                        if (vehicle.connectivity != null)
                          StatusChip(
                            label: vehicle.isOnline ? 'Online' : 'Offline',
                            type: vehicle.isOnline
                                ? ChipStatusType.info
                                : ChipStatusType.error,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isSelected)
                Icon(
                  Icons.check_circle_outline_rounded,
                  key: Key('profile_vehicle_selected_${vehicle.vehicleId}'),
                  color: colors.primary,
                  size: 28,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Select',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
