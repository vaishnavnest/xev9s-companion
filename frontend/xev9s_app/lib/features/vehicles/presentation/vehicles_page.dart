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
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  itemCount: vehicles.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (ctx, index) {
                    final vehicle = vehicles[index];
                    final isSelected = vehicle.vehicleId == selectedId;

                    return VehicleCard(
                      vehicle: vehicle,
                      isSelected: isSelected,
                      onEditName: () =>
                          _handleEditNickname(context, ref, vehicle),
                      onRemove: () =>
                          _handleRemoveVehicle(context, ref, vehicle),
                      onTap: () async {
                        if (vehicle.isPending) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('This vehicle is still pending association.'),
                            ),
                          );
                          return;
                        }

                        await ref
                            .read(selectedVehicleProvider.notifier)
                            .select(vehicle.vehicleId);
                        if (context.mounted) {
                          context.go('/home');
                        }
                      },
                    );
                  },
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
