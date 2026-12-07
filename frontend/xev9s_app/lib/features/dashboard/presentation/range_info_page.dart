import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/telemetry_info_scaffold.dart';

/// Detailed Range Information screen (/home/range) opened from the dashboard range card.
class RangeInfoPage extends StatelessWidget {
  const RangeInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TelemetryInfoScaffold(
      emptyIcon: Icons.route_rounded,
      emptyTitle: 'Range telemetry unavailable',
      cardsBuilder: (context, theme, vm) => [
        Card(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.route_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Estimated Range',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  vm.batteryRangeDisplay,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                    color: vm.isLiveValuesDimmed
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
                        : theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Estimated remaining driving distance based on current battery charge (${vm.batteryPercentDisplay}).',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Driving & Distance Context',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                TelemetryInfoMetricRow(
                  label: 'Odometer',
                  value: vm.odometerDisplay,
                ),
                const Divider(height: 20),
                TelemetryInfoMetricRow(
                  label: 'Current Speed',
                  value: vm.speedDisplay,
                ),
                const Divider(height: 20),
                TelemetryInfoMetricRow(
                  label: 'Vehicle State',
                  value: vm.vehicleStateLabel,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => context.go('/analytics'),
                    icon: const Icon(Icons.insights_outlined),
                    label: const Text('View Driving & Energy Analytics'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
