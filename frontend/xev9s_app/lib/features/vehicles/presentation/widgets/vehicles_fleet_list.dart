import 'package:material_ui/material_ui.dart';

import '../../domain/vehicle_summary.dart';
import '../vehicle_card.dart';

/// Scrollable fleet list showing registered vehicles and an add-vehicle card.
class VehiclesFleetList extends StatelessWidget {
  const VehiclesFleetList({
    super.key,
    required this.vehicles,
    required this.selectedId,
    required this.onSelectVehicle,
    required this.onAddVehicle,
  });

  final List<VehicleSummary> vehicles;
  final String? selectedId;
  final ValueChanged<VehicleSummary> onSelectVehicle;
  final VoidCallback onAddVehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final countLabel = vehicles.length == 1
        ? '1 VEHICLE'
        : '${vehicles.length} VEHICLES';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'REGISTERED FLEET',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.8,
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    countLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final vehicle in vehicles) ...[
              VehicleCard(
                vehicle: vehicle,
                isSelected: vehicle.vehicleId == selectedId,
                onTap: () => onSelectVehicle(vehicle),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 4),
            _AddVehicleCard(onTap: onAddVehicle),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _AddVehicleCard extends StatelessWidget {
  const _AddVehicleCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return InkWell(
      key: const Key('vehicles_add_card_btn'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colors.primary.withValues(alpha: 0.45),
            width: 1.5,
          ),
          color: colors.surface,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: colors.primaryContainer.withValues(alpha: 0.5),
              child: Icon(Icons.add, size: 20, color: colors.primary),
            ),
            const SizedBox(width: 10),
            Text(
              'Add Vehicle',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
