import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../dashboard_view_model.dart';
import 'battery_range_progress_bar.dart';
import 'dashboard_battery_card_header.dart';

class DashboardBatteryCard extends StatelessWidget {
  const DashboardBatteryCard({super.key, required this.vm});

  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BatteryCardColors.resolve(theme, vm);

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Semantics(
        label: vm.batterySemanticsLabel,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.go('/charging'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DashboardBatteryCardHeader(vm: vm, colors: colors),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'ESTIMATED RANGE',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          vm.batteryRangeDisplay,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: vm.isLiveValuesDimmed
                                ? theme.colorScheme.onSurface.withValues(
                                    alpha: 0.4,
                                  )
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                BatteryRangeProgressBar(
                  fraction: vm.isBatteryUnavailable
                      ? 0.0
                      : vm.batteryProgressFraction,
                  slideColor: colors.slideColor,
                  gradientColors: colors.slideGradient,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
