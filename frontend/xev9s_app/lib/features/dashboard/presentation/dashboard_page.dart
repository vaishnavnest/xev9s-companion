import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../../core/realtime/realtime_providers.dart';
import '../../../core/utils/unit_formatter.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../profile/application/preferences_provider.dart';
import '../../vehicles/application/vehicle_status_provider.dart';
import '../../vehicles/domain/vehicle_status.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import 'dashboard_view_model.dart';
import 'widgets/dashboard_content.dart';

/// Primary Dashboard screen displaying connected telemetry, range, battery,
/// vehicle controls, and real-time connectivity status for the active vehicle.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  Timer? _relativeTimeTimer;

  @override
  void initState() {
    super.initState();
    // Refresh the relative last-updated timestamp display every 30 seconds
    _relativeTimeTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _relativeTimeTimer?.cancel();
    super.dispose();
  }

  Widget _buildNoVehicleEmptyState(BuildContext context) {
    return Center(
      child: EmptyState(
        icon: Icons.directions_car_outlined,
        title: 'No vehicle selected',
        message: 'Pair your XEV 9S or add one to view its live dashboard.',
        actionLabel: 'Add Vehicle',
        onAction: () => context.push('/vehicles/add'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(realtimeCoordinatorProvider);
    final selectedVehicleId = ref.watch(selectedVehicleProvider);

    if (selectedVehicleId == null || selectedVehicleId.isEmpty) {
      return Scaffold(body: _buildNoVehicleEmptyState(context));
    }

    final statusAsync = ref.watch(vehicleStatusProvider);
    final refreshError = ref.watch(vehicleStatusRefreshErrorProvider);
    final connectionStateAsync = ref.watch(realtimeConnectionStateProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(vehicleStatusProvider.notifier).refresh(),
        child: AsyncValueView<VehicleStatus?>(
          value: statusAsync,
          onRetry: () => ref.read(vehicleStatusProvider.notifier).refresh(),
          data: (status) {
            if (status == null) {
              return _buildNoVehicleEmptyState(context);
            }

            final formatter = ref.watch(unitFormatterProvider);
            final lowBatteryThreshold = ref.watch(lowBatteryThresholdProvider);
            final vm = DashboardViewModel(
              status: status,
              formatter: formatter,
              lowBatteryThresholdPercent: lowBatteryThreshold,
            );
            return DashboardContent(
              vm: vm,
              refreshError: refreshError,
              connectionState:
                  connectionStateAsync.asData?.value ??
                  ref.read(realtimeServiceProvider).currentConnectionState,
            );
          },
        ),
      ),
    );
  }
}
