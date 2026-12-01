import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/application/auth_controller.dart';
import '../application/vehicles_controller.dart';
import '../data/vehicle_repository.dart';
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

  Future<void> _handleEditNickname(
    BuildContext context,
    WidgetRef ref,
    VehicleSummary vehicle,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _EditNicknameDialog(initialName: vehicle.name),
    );

    if (newName == null || newName == vehicle.name.trim()) return;

    try {
      await ref
          .read(vehicleNicknameRepositoryProvider)
          .updateVehicleName(vehicle.vehicleId, newName);
      await ref.read(vehiclesControllerProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Vehicle nickname updated')),
          );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("Couldn't update nickname. Try again."),
            ),
          );
      }
    }
  }

  Future<void> _handleRemoveVehicle(
    BuildContext context,
    WidgetRef ref,
    VehicleSummary vehicle,
  ) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Remove vehicle?',
      content: 'Remove ${vehicle.displayName} from your account?',
      confirmLabel: 'Remove',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    try {
      await ref
          .read(vehicleNicknameRepositoryProvider)
          .removeVehicle(vehicle.vehicleId);
      if (ref.read(selectedVehicleProvider) == vehicle.vehicleId) {
        await ref.read(selectedVehicleProvider.notifier).clear();
      }
      await ref.read(vehiclesControllerProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('${vehicle.displayName} removed')),
          );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("Couldn't remove vehicle. Try again."),
            ),
          );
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
                        onEditName: () =>
                            _handleEditNickname(context, ref, vehicle),
                        onRemove: () =>
                            _handleRemoveVehicle(context, ref, vehicle),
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

class _EditNicknameDialog extends StatefulWidget {
  const _EditNicknameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditNicknameDialog> createState() => _EditNicknameDialogState();
}

class _EditNicknameDialogState extends State<_EditNicknameDialog> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit vehicle nickname'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('vehicle_nickname_field'),
          controller: _controller,
          autofocus: true,
          maxLength: AppConstants.maxNameLength,
          decoration: const InputDecoration(
            labelText: 'Nickname',
            hintText: 'e.g. XEV 9S Performance',
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter a nickname';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_vehicle_nickname_button'),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
