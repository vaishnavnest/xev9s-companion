import 'package:material_ui/material_ui.dart';

import '../../../vehicles/domain/vehicle_summary.dart';
import 'profile_section_widgets.dart';
import 'profile_vehicle_row.dart';

class ProfileVehiclesCard extends StatelessWidget {
  const ProfileVehiclesCard({
    super.key,
    required this.vehicles,
    required this.selectedVehicleId,
    required this.onSelectVehicle,
    required this.onAddVehicle,
    required this.onManageVehicles,
  });

  final List<VehicleSummary> vehicles;
  final String? selectedVehicleId;
  final ValueChanged<VehicleSummary> onSelectVehicle;
  final VoidCallback onAddVehicle;
  final VoidCallback onManageVehicles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final associatedCount = vehicles.where((v) => v.isAssociated).length;

    return Card(
      key: const Key('profile_vehicles_card'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileSectionHeader(
              title: 'Vehicles',
              trailing: vehicles.isNotEmpty
                  ? ProfilePillBadge(
                      label: '$associatedCount Associated',
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            if (vehicles.isEmpty) ...[
              Text(
                'No vehicles yet',
                key: const Key('profile_no_vehicles_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  key: const Key('profile_add_vehicle_btn'),
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: onAddVehicle,
                  icon: const Icon(Icons.add),
                  label: const Text('Add vehicle'),
                ),
              ),
            ] else ...[
              for (final vehicle in vehicles)
                ProfileVehicleRow(
                  vehicle: vehicle,
                  isSelected: vehicle.vehicleId == selectedVehicleId,
                  onTap: () => onSelectVehicle(vehicle),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('profile_add_vehicle_btn'),
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      onPressed: onAddVehicle,
                      icon: const Icon(Icons.add),
                      label: const Text('Add vehicle'),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: TextButton.icon(
                      key: const Key('profile_manage_vehicles_btn'),
                      onPressed: onManageVehicles,
                      icon: const Icon(Icons.directions_car_outlined),
                      label: const Text('Manage vehicles  ›'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
