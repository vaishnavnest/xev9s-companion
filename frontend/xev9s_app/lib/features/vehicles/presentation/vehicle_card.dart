import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/status_chip.dart';
import '../domain/association_status.dart';
import '../domain/vehicle_connectivity.dart';
import '../domain/vehicle_summary.dart';
import 'vehicle_switch_handshake.dart';

/// Reusable card displaying vehicle details, association status, and connectivity.
class VehicleCard extends StatelessWidget {
  const VehicleCard({
    super.key,
    required this.vehicle,
    required this.isSelected,
    required this.onTap,
    this.onEditName,
    this.onRemove,
  });

  final VehicleSummary vehicle;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onEditName;
  final VoidCallback? onRemove;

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

    return Card(
      elevation: isSelected ? 2 : 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: isSelected
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: status badge + edit/remove/selection indicator
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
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
                            color: isSelected
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isSelected ? 'Active Vehicle' : 'Standby',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isSelected
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (onEditName != null)
                    IconButton(
                      key: Key('edit_vehicle_name_${vehicle.vehicleId}'),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      tooltip: 'Edit nickname',
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: onEditName,
                    ),
                  if (onRemove != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      key: Key('remove_vehicle_${vehicle.vehicleId}'),
                      icon: Icon(
                        Icons.delete_outline,
                        size: 20,
                        color: colors.error,
                      ),
                      tooltip: 'Remove vehicle',
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: onRemove,
                    ),
                  ],
                  const SizedBox(width: 6),
                  if (isSelected)
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check,
                        size: 16,
                        color: colors.onPrimary,
                      ),
                    )
                  else
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.outlineVariant,
                          width: 1.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              // Middle row: vehicle name/model + VIN pill on left, squircle car icon on right
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicle.model,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (vehicle.name.trim().isNotEmpty &&
                            vehicle.name != vehicle.model) ...[
                          const SizedBox(height: 2),
                          Text(
                            vehicle.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              'VIN / ID:',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest
                                    .withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                vehicle.identifier,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.primaryContainer.withValues(alpha: 0.4)
                          : colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? colors.primary.withValues(alpha: 0.3)
                            : colors.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    child: EvSilhouetteIcon(
                      color:
                          isSelected ? colors.primary : colors.onSurfaceVariant,
                      accentColor: isSelected
                          ? const Color(0xFF06B6D4)
                          : colors.onSurfaceVariant.withValues(alpha: 0.6),
                      width: 40,
                      height: 22,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              // Bottom row: association/connectivity chips on left, state/switch prompt on right
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      associationChip,
                      ?connectivityChip,
                    ],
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
