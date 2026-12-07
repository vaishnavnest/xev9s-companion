import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/application/auth_controller.dart';
import '../application/vehicles_controller.dart';
import '../domain/vehicle_summary.dart';
import '../selected_vehicle_provider.dart';
import 'vehicle_switch_handshake.dart';
import 'widgets/vehicles_fleet_list.dart';

class VehiclesPage extends ConsumerWidget {
  const VehiclesPage({super.key});

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Log out?',
      content: 'You will need to sign in again.',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (confirmed) {
      await ref.read(authControllerProvider.notifier).logout();
      if (context.mounted) {
        context.go('/login');
      }
    }
  }

  Future<void> _handleSelectVehicle(
    BuildContext context,
    WidgetRef ref,
    VehicleSummary vehicle,
  ) async {
    if (vehicle.isPending) {
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: 'This vehicle is still pending association.',
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.warningColor,
      );
      return;
    }

    await switchVehicleWithHandshake(context, ref, vehicle);
    if (context.mounted) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<String?>(selectedVehicleProvider, (previous, next) {
      if ((previous == null || previous.isEmpty) &&
          next != null &&
          next.isNotEmpty &&
          context.mounted) {
        context.go('/home');
      }
    });

    final vehiclesAsync = ref.watch(vehiclesControllerProvider);
    final selectedId = ref.watch(selectedVehicleProvider);
    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Vehicles'),
        actions: [
          if (isWide)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add Vehicle'),
                onPressed: () => context.push('/vehicles/add'),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (value) {
              if (value == 'logout') {
                _handleLogout(context, ref);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 20),
                    SizedBox(width: 8),
                    Text('Log out'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: !isWide
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/vehicles/add'),
              icon: const Icon(Icons.add),
              label: const Text('Add Vehicle'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(vehiclesControllerProvider.notifier).refresh(),
        child: AsyncValueView<List<VehicleSummary>>(
          value: vehiclesAsync,
          onRetry: () =>
              ref.read(vehiclesControllerProvider.notifier).refresh(),
          empty: EmptyState(
            icon: Icons.directions_car_outlined,
            title: 'No vehicles yet',
            message: 'Pair your XEV 9S to get started with remote commands and telemetry.',
            actionLabel: 'Add Vehicle',
            onAction: () => context.push('/vehicles/add'),
          ),
          isEmpty: (list) => list.isEmpty,
          data: (vehicles) => VehiclesFleetList(
            vehicles: vehicles,
            selectedId: selectedId,
            onSelectVehicle: (v) => _handleSelectVehicle(context, ref, v),
            onAddVehicle: () => context.push('/vehicles/add'),
          ),
        ),
      ),
    );
  }
}
