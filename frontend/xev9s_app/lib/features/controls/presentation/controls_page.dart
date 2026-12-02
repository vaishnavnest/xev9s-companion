import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../../shared/widgets/async_value_view.dart';
import '../../vehicles/application/vehicle_status_provider.dart';
import '../../vehicles/domain/vehicle_status.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import 'widgets/controls_body.dart';

/// Remote Controls main screen (UC-05).
class ControlsPage extends ConsumerWidget {
  const ControlsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicleId = ref.watch(selectedVehicleProvider);
    final statusAsync = ref.watch(vehicleStatusProvider);

    if (vehicleId == null || vehicleId.isEmpty) {
      return const Scaffold(body: Center(child: Text('No vehicle selected')));
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(vehicleStatusProvider.notifier).refresh(),
        child: AsyncValueView<VehicleStatus?>(
          value: statusAsync,
          data: (status) {
            if (status == null) {
              return const Center(child: Text('Vehicle status unavailable'));
            }
            return ControlsBody(vehicleId: vehicleId, status: status);
          },
        ),
      ),
    );
  }
}
