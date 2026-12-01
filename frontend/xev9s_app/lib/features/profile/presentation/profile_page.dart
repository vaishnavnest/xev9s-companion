import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/domain/vehicle_summary.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/preferences_provider.dart';
import '../application/profile_provider.dart';
import '../domain/preferences.dart';
import '../domain/user_profile.dart';
import 'profile_view_model.dart';

/// Profile overview page (`/profile`, UC-09).
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Log out?',
      content: 'You will need to sign in again.',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (confirmed) {
      await ref.read(preferencesProvider.notifier).resetOnLogout();
      await ref.read(authControllerProvider.notifier).logout();
      if (context.mounted) {
        context.go('/login');
      }
    }
  }

  Future<void> _copyEmail(BuildContext context, String email) async {
    await Clipboard.setData(ClipboardData(text: email));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email copied')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final vehiclesAsync = ref.watch(vehiclesControllerProvider);
    final selectedVehicleId = ref.watch(selectedVehicleProvider);
    final units = ref.watch(unitPreferencesProvider);
    final prefsAsync = ref.watch(preferencesProvider);
    final lowBatteryThreshold = ref.watch(lowBatteryThresholdProvider);

    final notifPrefs = prefsAsync.asData?.value.notifications ??
        NotificationPreferences.defaults().copyWith(
          lowBatteryThresholdPercent: lowBatteryThreshold,
        );

    return Scaffold(
      body: AsyncValueView<UserProfile>(
        value: profileAsync,
        onRetry: () => ref.read(profileProvider.notifier).refresh(),
        data: (profile) {
          final vehicles =
              vehiclesAsync.asData?.value ?? const <VehicleSummary>[];
          return RefreshIndicator(
            onRefresh: () => ref.read(profileProvider.notifier).refresh(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _AccountCard(
                        profile: profile,
                        onCopyEmail: () => _copyEmail(context, profile.email),
                        onEditProfile: () => context.go('/profile/edit'),
                      ),
                      const SizedBox(height: 16),
                      _VehiclesCard(
                        vehicles: vehicles,
                        selectedVehicleId: selectedVehicleId,
                        onSelectVehicle: (id) => ref
                            .read(selectedVehicleProvider.notifier)
                            .select(id),
                        onAddVehicle: () => context.push('/vehicles/add'),
                        onManageVehicles: () => context.go('/vehicles'),
                      ),
                      const SizedBox(height: 16),
                      _PreferencesCard(
                        units: units,
                        notifications: notifPrefs,
                        onOpenPreferences: () =>
                            context.go('/profile/preferences'),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        button: true,
                        label: 'Log out',
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            key: const Key('profile_logout_btn'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor:
                                  Theme.of(context).colorScheme.error,
                              side: BorderSide(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            onPressed: () => _handleLogout(context, ref),
                            icon: const Icon(Icons.logout),
                            label: const Text('Log out'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.profile,
    required this.onCopyEmail,
    required this.onEditProfile,
  });

  final UserProfile profile;
  final VoidCallback onCopyEmail;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final memberSince = ProfileViewModel.memberSinceLabel(profile.createdAt);

    return Card(
      key: const Key('profile_account_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Semantics(
                  label: 'Profile avatar for ${profile.name}',
                  child: CircleAvatar(
                    key: const Key('profile_avatar'),
                    radius: 28,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text(
                      ProfileViewModel.initials(profile.name),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        key: const Key('profile_name_text'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: SelectableText(
                              profile.email,
                              key: const Key('profile_email_text'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('profile_copy_email_btn'),
                            onPressed: onCopyEmail,
                            icon: const Icon(Icons.copy_outlined, size: 18),
                            tooltip: 'Copy email',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                        ],
                      ),
                      if (memberSince != null)
                        Text(
                          memberSince,
                          key: const Key('profile_member_since_text'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('profile_edit_btn'),
                onPressed: onEditProfile,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit profile'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehiclesCard extends StatelessWidget {
  const _VehiclesCard({
    required this.vehicles,
    required this.selectedVehicleId,
    required this.onSelectVehicle,
    required this.onAddVehicle,
    required this.onManageVehicles,
  });

  final List<VehicleSummary> vehicles;
  final String? selectedVehicleId;
  final ValueChanged<String> onSelectVehicle;
  final VoidCallback onAddVehicle;
  final VoidCallback onManageVehicles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('profile_vehicles_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vehicles',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            if (vehicles.isEmpty) ...[
              Text(
                'No vehicles yet',
                key: const Key('profile_no_vehicles_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  key: const Key('profile_add_vehicle_btn'),
                  onPressed: onAddVehicle,
                  icon: const Icon(Icons.add),
                  label: const Text('Add vehicle'),
                ),
              ),
            ] else ...[
              for (final vehicle in vehicles)
                _VehicleRow(
                  vehicle: vehicle,
                  isSelected: vehicle.vehicleId == selectedVehicleId,
                  onTap: () => onSelectVehicle(vehicle.vehicleId),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('profile_add_vehicle_btn'),
                      onPressed: onAddVehicle,
                      icon: const Icon(Icons.add),
                      label: const Text('Add vehicle'),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: TextButton.icon(
                      key: const Key('profile_manage_vehicles_btn'),
                      onPressed: onManageVehicles,
                      icon: const Icon(Icons.directions_car_outlined),
                      label: const Text('Manage vehicles'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VehicleRow extends StatelessWidget {
  const _VehicleRow({
    required this.vehicle,
    required this.isSelected,
    required this.onTap,
  });

  final VehicleSummary vehicle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${vehicle.displayName}, ${vehicle.model}, ${vehicle.identifier}',
      child: InkWell(
        key: Key('profile_vehicle_row_${vehicle.vehicleId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.35)
                : colors.surfaceContainerLow,
            border: Border.all(
              color: isSelected ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.displayName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${vehicle.model} • ${vehicle.identifier}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusChip(
                          label: vehicle.isAssociated ? 'Associated' : 'Pending',
                          type: vehicle.isAssociated
                              ? ChipStatusType.success
                              : ChipStatusType.warning,
                        ),
                        if (vehicle.connectivity != null)
                          StatusChip(
                            label: vehicle.isOnline ? 'Online' : 'Offline',
                            type: vehicle.isOnline
                                ? ChipStatusType.info
                                : ChipStatusType.error,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  key: Key('profile_vehicle_selected_${vehicle.vehicleId}'),
                  color: colors.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreferencesCard extends StatelessWidget {
  const _PreferencesCard({
    required this.units,
    required this.notifications,
    required this.onOpenPreferences,
  });

  final UnitPreferences units;
  final NotificationPreferences notifications;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('profile_preferences_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Preferences',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              ProfileViewModel.distanceSummary(units),
              key: const Key('profile_pref_distance_summary'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              ProfileViewModel.temperatureSummary(units),
              key: const Key('profile_pref_temp_summary'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              ProfileViewModel.lowBatterySummary(notifications),
              key: const Key('profile_pref_battery_summary'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              ProfileViewModel.alertsSummary(notifications),
              key: const Key('profile_pref_alerts_summary'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('profile_preferences_btn'),
                onPressed: onOpenPreferences,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Preferences'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
