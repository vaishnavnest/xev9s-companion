import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/unit_formatter.dart';
import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/stale_banner.dart';
import '../../../profile/application/preferences_provider.dart';
import '../../../vehicles/application/vehicle_status_provider.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../dashboard_view_model.dart';

/// Shared scaffold for detailed telemetry pages (/home/battery, /home/range).
class TelemetryInfoScaffold extends ConsumerWidget {
  const TelemetryInfoScaffold({
    super.key,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.cardsBuilder,
  });

  final IconData emptyIcon;
  final String emptyTitle;
  final List<Widget> Function(
    BuildContext context,
    ThemeData theme,
    DashboardViewModel vm,
  )
  cardsBuilder;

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
              return Center(
                child: EmptyState(
                  icon: emptyIcon,
                  title: emptyTitle,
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
                            ...cardsBuilder(context, theme, vm),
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

/// Key-value metric row used inside telemetry info cards.
class TelemetryInfoMetricRow extends StatelessWidget {
  const TelemetryInfoMetricRow({
    super.key,
    required this.label,
    required this.value,
  });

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
