import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../../domain/association_status.dart';
import '../../domain/vehicle_connectivity.dart';
import '../../domain/vehicle_summary.dart';

/// Top row of [VehicleCard] showing Active/Standby pill and selection circle.
class VehicleSelectionHeader extends StatelessWidget {
  const VehicleSelectionHeader({super.key, required this.isSelected});

  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.5)
                : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: isSelected ? colors.primary : colors.onSurfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isSelected ? 'Active Vehicle' : 'Standby',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isSelected ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        if (isSelected)
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check, size: 16, color: colors.onPrimary),
          )
        else
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.outlineVariant, width: 1.5),
            ),
          ),
      ],
    );
  }
}

/// Bottom row of [VehicleCard] showing association/connectivity chips and the
/// ready/switch prompt.
class VehicleCardFooter extends StatelessWidget {
  const VehicleCardFooter({
    super.key,
    required this.vehicle,
    required this.isSelected,
  });

  final VehicleSummary vehicle;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final associationChip = switch (vehicle.associationStatus) {
      AssociationStatus.associated => const StatusChip(
        label: 'Associated',
        type: ChipStatusType.success,
        icon: Icons.check_circle_outline,
      ),
      AssociationStatus.pending => const StatusChip(
        label: 'Pending',
        type: ChipStatusType.warning,
        icon: Icons.hourglass_top_outlined,
      ),
      AssociationStatus.unknown => const StatusChip(
        label: 'Unknown',
        type: ChipStatusType.info,
      ),
    };

    final connectivityChip = switch (vehicle.connectivity) {
      VehicleConnectivity.online => const StatusChip(
        label: 'Online',
        type: ChipStatusType.success,
        icon: Icons.cloud_done_outlined,
      ),
      VehicleConnectivity.offline => const StatusChip(
        label: 'Offline',
        type: ChipStatusType.info,
        icon: Icons.cloud_off_outlined,
      ),
      _ => null,
    };

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [associationChip, ?connectivityChip],
        ),
        if (isSelected && vehicle.isOnline)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Ready to Drive',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          )
        else if (!isSelected && vehicle.isAssociated)
          Text(
            'Switch to this vehicle \u2192',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}
