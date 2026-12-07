import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/battery_range_progress_bar.dart';
import 'widgets/dashboard_battery_card_header.dart';
import 'widgets/telemetry_info_scaffold.dart';

/// Detailed Battery Information screen (/home/battery) opened from the dashboard battery card.
class BatteryInfoPage extends StatelessWidget {
  const BatteryInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TelemetryInfoScaffold(
      emptyIcon: Icons.battery_unknown_rounded,
      emptyTitle: 'Battery telemetry unavailable',
      cardsBuilder: (context, theme, vm) {
        final colors = BatteryCardColors.resolve(theme, vm);
        return [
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
                  DashboardBatteryCardHeader(vm: vm, colors: colors),
                  const SizedBox(height: 16),
                  Text(
                    vm.batteryPercentDisplay,
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.0,
                      color: vm.isLiveValuesDimmed
                          ? colors.slideColor.withValues(alpha: 0.4)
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
                  TelemetryInfoMetricRow(
                    label: 'Battery Status',
                    value: vm.batteryLevelLabel,
                  ),
                  const Divider(height: 20),
                  TelemetryInfoMetricRow(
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
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TelemetryInfoMetricRow(
                    label: 'State',
                    value: vm.chargingStateDisplay,
                  ),
                  const Divider(height: 20),
                  TelemetryInfoMetricRow(
                    label: 'Charging Power',
                    value: vm.chargingPowerDisplay,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => context.go('/charging'),
                      icon: const Icon(Icons.bolt_rounded),
                      label: const Text('Manage Charging & Schedule'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ];
      },
    );
  }
}
