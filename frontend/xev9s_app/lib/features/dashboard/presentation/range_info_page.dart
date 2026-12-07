import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/unit_formatter.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/stale_banner.dart';
import '../../profile/application/preferences_provider.dart';
import '../../vehicles/application/vehicle_status_provider.dart';
import '../../vehicles/domain/vehicle_status.dart';
import 'dashboard_view_model.dart';

/// Detailed Range Information screen (/home/range) opened from the dashboard range card.
class RangeInfoPage extends ConsumerWidget {
  const RangeInfoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(vehicleStatusProvider);
    final formatter = ref.watch(unitFormatterProvider);
    final lowBatteryThreshold = ref.watch(lowBatteryThresholdProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(vehicleStatusProvider.notifier).refresh(),
        child: AsyncValueView<VehicleStatus?>(
          value: statusAsync,
          onRetry: () => ref.read(vehicleStatusProvider.notifier).refresh(),
          data: (status) {
            if (status == null) {
              return const Center(
                child: EmptyState(
                  icon: Icons.route_rounded,
                  title: 'Range telemetry unavailable',
                  message: 'No live telemetry is available for this vehicle.',
                ),
              );
            }

            final vm = DashboardViewModel(
              status: status,
              formatter: formatter,
              lowBatteryThresholdPercent: lowBatteryThreshold,
            );
            final theme = Theme.of(context);

            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (vm.showStale)
                        StaleBanner(
                          message: vm.staleBannerMessage,
                          lastUpdatedAt: vm.status.lastUpdatedAt,
                        ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => context.go('/home'),
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                ),
                                label: const Text('Back to Dashboard'),
                              ),
                            ),
                            const SizedBox(height: 8),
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
                                        Icon(
                                          Icons.route_rounded,
                                          color: theme.colorScheme.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Estimated Range',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      vm.batteryRangeDisplay,
                                      style: theme.textTheme.displayMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -1.0,
                                            color: vm.isLiveValuesDimmed
                                                ? theme.colorScheme.onSurface
                                                      .withValues(alpha: 0.4)
                                                : theme.colorScheme.primary,
                                          ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Estimated remaining driving distance based on current battery charge (${vm.batteryPercentDisplay}).',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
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
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 12),
                                    _RangeMetricRow(
                                      label: 'Odometer',
                                      value: vm.odometerDisplay,
                                    ),
                                    const Divider(height: 20),
                                    _RangeMetricRow(
                                      label: 'Current Speed',
                                      value: vm.speedDisplay,
                                    ),
                                    const Divider(height: 20),
                                    _RangeMetricRow(
                                      label: 'Vehicle State',
                                      value: vm.vehicleStateLabel,
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: () =>
                                            context.go('/analytics'),
                                        icon: const Icon(
                                          Icons.insights_outlined,
                                        ),
                                        label: const Text(
                                          'View Driving & Energy Analytics',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Last updated ${vm.relativeLastUpdated} (${vm.exactLastUpdated})',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RangeMetricRow extends StatelessWidget {
  const _RangeMetricRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
