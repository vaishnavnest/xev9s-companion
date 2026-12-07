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
import 'widgets/battery_range_progress_bar.dart';
import 'widgets/dashboard_battery_card_header.dart';

/// Detailed Battery Information screen (/home/battery) opened from the dashboard battery card.
class BatteryInfoPage extends ConsumerWidget {
  const BatteryInfoPage({super.key});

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
                  icon: Icons.battery_unknown_rounded,
                  title: 'Battery telemetry unavailable',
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
            final colors = BatteryCardColors.resolve(theme, vm);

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
                                    DashboardBatteryCardHeader(
                                      vm: vm,
                                      colors: colors,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      vm.batteryPercentDisplay,
                                      style: theme.textTheme.displayMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -1.0,
                                            color: vm.isLiveValuesDimmed
                                                ? colors.slideColor.withValues(
                                                    alpha: 0.4,
                                                  )
                                                : colors.slideColor,
                                          ),
                                    ),
                                    const SizedBox(height: 16),
                                    BatteryRangeProgressBar(
                                      fraction: vm.isBatteryUnavailable
                                          ? 0.0
                                          : vm.batteryProgressFraction,
                                      slideColor: colors.slideColor,
                                      gradientColors: colors.slideGradient,
                                    ),
                                    const SizedBox(height: 16),
                                    _InfoMetricRow(
                                      label: 'Battery Status',
                                      value: vm.batteryLevelLabel,
                                    ),
                                    const Divider(height: 20),
                                    _InfoMetricRow(
                                      label: 'Low Battery Alert Threshold',
                                      value: '${vm.lowBatteryThresholdPercent}%',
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
                                      'Charging Status',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 12),
                                    _InfoMetricRow(
                                      label: 'State',
                                      value: vm.chargingStateDisplay,
                                    ),
                                    const Divider(height: 20),
                                    _InfoMetricRow(
                                      label: 'Charging Power',
                                      value: vm.chargingPowerDisplay,
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed: () =>
                                            context.go('/charging'),
                                        icon: const Icon(Icons.bolt_rounded),
                                        label: const Text(
                                          'Manage Charging & Schedule',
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

class _InfoMetricRow extends StatelessWidget {
  const _InfoMetricRow({required this.label, required this.value});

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
