import 'package:material_ui/material_ui.dart';

import '../../../../core/realtime/realtime_service.dart';
import '../../../../shared/widgets/stale_banner.dart';
import '../dashboard_view_model.dart';
import 'dashboard_battery_card.dart';
import 'dashboard_charging_card.dart';
import 'dashboard_footer_row.dart';
import 'dashboard_header.dart';
import 'dashboard_quick_actions.dart';
import 'dashboard_range_card.dart';
import 'dashboard_vehicle_info_card.dart';

class DashboardContent extends StatelessWidget {
  const DashboardContent({
    super.key,
    required this.vm,
    this.refreshError,
    required this.connectionState,
  });

  final DashboardViewModel vm;
  final Object? refreshError;
  final RealtimeConnectionState connectionState;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (vm.showStale)
                StaleBanner(
                  message: vm.staleBannerMessage,
                  lastUpdatedAt: vm.status.lastUpdatedAt,
                ),
              if (refreshError != null)
                Container(
                  color: Colors.amber.shade50,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: Colors.amber.shade900,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Could not refresh latest telemetry. Showing saved status.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashboardHeader(vm: vm),
                    const SizedBox(height: 16),
                    if (!isWide) ...[
                      DashboardBatteryCard(vm: vm),
                      const SizedBox(height: 12),
                      DashboardRangeCard(vm: vm),
                      const SizedBox(height: 12),
                      DashboardVehicleInfoCard(vm: vm),
                      const SizedBox(height: 12),
                      DashboardChargingCard(vm: vm),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                DashboardBatteryCard(vm: vm),
                                const SizedBox(height: 12),
                                DashboardRangeCard(vm: vm),
                                const SizedBox(height: 12),
                                DashboardChargingCard(vm: vm),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: DashboardVehicleInfoCard(vm: vm)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    const DashboardQuickActions(),
                    const SizedBox(height: 16),
                    DashboardFooterRow(
                      vm: vm,
                      connectionState: connectionState,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
