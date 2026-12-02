import 'package:material_ui/material_ui.dart';

import '../dashboard_view_model.dart';

class DashboardVehicleInfoCard extends StatelessWidget {
  const DashboardVehicleInfoCard({super.key, required this.vm});

  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.speed_rounded,
                  color: theme.colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  'Vehicle Telemetry',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _VehicleInfoRow(
              icon: Icons.alt_route_rounded,
              title: 'Odometer',
              value: vm.odometerDisplay,
            ),
            const Divider(height: 20),
            _VehicleInfoRow(
              icon: Icons.speed_outlined,
              title: 'Current Speed',
              value: vm.speedDisplay,
              isDimmed: vm.isLiveValuesDimmed,
            ),
            const Divider(height: 20),
            _VehicleInfoRow(
              icon: vm.lockStateIcon,
              title: 'Doors & Closures',
              value: vm.lockStateDisplay,
            ),
            const Divider(height: 20),
            _VehicleInfoRow(
              icon: Icons.ac_unit_rounded,
              title: 'Climate Pre-conditioning',
              value: vm.preconditioningDisplay,
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleInfoRow extends StatelessWidget {
  const _VehicleInfoRow({
    required this.icon,
    required this.title,
    required this.value,
    this.isDimmed = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool isDimmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.bold,
      color: isDimmed
          ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
          : null,
    );

    return Row(
      children: [
        Icon(
          icon,
          size: 20,
          color: isDimmed
              ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4)
              : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDimmed
                  ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(value, style: valueStyle),
      ],
    );
  }
}
