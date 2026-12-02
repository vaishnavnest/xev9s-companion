import 'package:material_ui/material_ui.dart';

import '../domain/vehicle_summary.dart';
import 'vehicle_switch_handshake.dart';
import 'widgets/vehicle_card_badges.dart';

/// Reusable card displaying vehicle details, association status, and connectivity.
class VehicleCard extends StatelessWidget {
  const VehicleCard({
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
              VehicleSelectionHeader(isSelected: isSelected),
              const SizedBox(height: 14),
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
                      color: isSelected
                          ? colors.primary
                          : colors.onSurfaceVariant,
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
              VehicleCardFooter(vehicle: vehicle, isSelected: isSelected),
            ],
          ),
        ),
      ),
    );
  }
}
