import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/application/auth_controller.dart';
import '../application/vehicles_controller.dart';
import '../domain/vehicle_summary.dart';
import '../selected_vehicle_provider.dart';
import 'vehicle_card.dart';
import 'vehicle_switch_handshake.dart';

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
        onRefresh: () => ref.read(vehiclesControllerProvider.notifier).refresh(),
        child: AsyncValueView<List<VehicleSummary>>(
          value: vehiclesAsync,
          onRetry: () => ref.read(vehiclesControllerProvider.notifier).refresh(),
          empty: EmptyState(
            icon: Icons.directions_car_outlined,
            title: 'No vehicles yet',
            message: 'Pair your XEV 9S to get started with remote commands and telemetry.',
            actionLabel: 'Add Vehicle',
            onAction: () => context.push('/vehicles/add'),
          ),
          isEmpty: (list) => list.isEmpty,
          data: (vehicles) {
            final colors = Theme.of(context).colorScheme;
            final theme = Theme.of(context);
            final countLabel = vehicles.length == 1
                ? '1 VEHICLE'
                : '${vehicles.length} VEHICLES';

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'REGISTERED FLEET',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.8,
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            countLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final vehicle in vehicles) ...[
                      VehicleCard(
                        vehicle: vehicle,
                        isSelected: vehicle.vehicleId == selectedId,
                        onTap: () async {
                          if (vehicle.isPending) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'This vehicle is still pending association.',
                                ),
                              ),
                            );
                            return;
                          }

                          await switchVehicleWithHandshake(
                            context,
                            ref,
                            vehicle,
                          );
                          if (context.mounted) {
                            context.go('/home');
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 4),
                    InkWell(
                      key: const Key('vehicles_add_card_btn'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => context.push('/vehicles/add'),
                      child: Container(
                        height: 64,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.45),
                            width: 1.5,
                          ),
                          color: colors.surface,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: colors.primaryContainer
                                  .withValues(alpha: 0.5),
                              child: Icon(
                                Icons.add,
                                size: 20,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Add Vehicle',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
