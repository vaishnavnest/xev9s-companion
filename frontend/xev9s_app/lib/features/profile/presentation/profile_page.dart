import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/application/auth_controller.dart';
import '../../notifications/domain/notification_enums.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/domain/vehicle_summary.dart';
import '../../vehicles/presentation/vehicle_switch_handshake.dart';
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
                        vehicleCount: vehicles.length,
                        onCopyEmail: () => _copyEmail(context, profile.email),
                        onEditProfile: () => context.go('/profile/edit'),
                      ),
                      const SizedBox(height: 16),
                      _VehiclesCard(
                        vehicles: vehicles,
                        selectedVehicleId: selectedVehicleId,
                        onSelectVehicle: (vehicle) =>
                            switchVehicleWithHandshake(context, ref, vehicle),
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
                      const SizedBox(height: 20),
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
                                color: Theme.of(context)
                                    .colorScheme
                                    .error
                                    .withValues(alpha: 0.4),
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _handleLogout(context, ref),
                            icon: const Icon(Icons.logout_rounded),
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
    required this.vehicleCount,
    required this.onCopyEmail,
    required this.onEditProfile,
  });

  final UserProfile profile;
  final int vehicleCount;
  final VoidCallback onCopyEmail;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final memberSince = ProfileViewModel.memberSinceLabel(profile.createdAt);
    final fleetLabel =
        vehicleCount == 1 ? '1 Vehicle' : '$vehicleCount Vehicles';

    return Card(
      key: const Key('profile_account_card'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.surface,
              colors.primaryContainer.withValues(alpha: 0.18),
            ],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Semantics(
                  label: 'Profile avatar for ${profile.name}',
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        key: const Key('profile_avatar'),
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: colors.primary, width: 2),
                        ),
                        child: Text(
                          ProfileViewModel.initials(profile.name),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.surface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.check,
                            size: 12,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    ],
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
                      const SizedBox(height: 2),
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
                            icon: const Icon(Icons.copy_outlined, size: 16),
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
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'FLEET',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    fleetLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('profile_edit_btn'),
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                ),
                onPressed: onEditProfile,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit profile'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w700,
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
  final ValueChanged<VehicleSummary> onSelectVehicle;
  final VoidCallback onAddVehicle;
  final VoidCallback onManageVehicles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final associatedCount = vehicles.where((v) => v.isAssociated).length;

    return Card(
      key: const Key('profile_vehicles_card'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              title: 'Vehicles',
              trailing: vehicles.isNotEmpty
                  ? _PillBadge(
                      label: '$associatedCount Associated',
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                    )
                  : null,
            ),
            const SizedBox(height: 14),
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
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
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
                  onTap: () => onSelectVehicle(vehicle),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('profile_add_vehicle_btn'),
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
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
                      label: const Text('Manage vehicles  ›'),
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
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.28)
                : colors.surfaceContainerLow,
            border: Border.all(
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            vehicle.displayName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 8),
                          _PillBadge(
                            label: 'ACTIVE',
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${vehicle.model} • ${vehicle.identifier}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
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
              const SizedBox(width: 8),
              if (isSelected)
                Icon(
                  Icons.check_circle_outline_rounded,
                  key: Key('profile_vehicle_selected_${vehicle.vehicleId}'),
                  color: colors.primary,
                  size: 28,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Select',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
    final isLowBatteryOn =
        notifications.enabledTypes.contains(NotificationType.lowBattery);
    final totalTypes = NotificationPreferences.allTypes.length;
    final enabledCount = notifications.enabledTypes
        .where((t) => t != NotificationType.unknown)
        .length;

    return Card(
      key: const Key('profile_preferences_card'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(
              title: 'Preferences',
              trailing: _PillBadge(
                label: 'SYNCHRONIZED',
                backgroundColor:
                    colors.primaryContainer.withValues(alpha: 0.45),
                foregroundColor: colors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _UnitMiniTile(
                    key: const Key('profile_pref_distance_summary'),
                    badgeText: units.distance.shortLabel.toUpperCase(),
                    label: 'Distance',
                    value: units.distance.shortLabel,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _UnitMiniTile(
                    key: const Key('profile_pref_temp_summary'),
                    badgeText: units.temperature.shortLabel,
                    label: 'Temp',
                    value: units.temperature.shortLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PrefSummaryRow(
              key: const Key('profile_pref_battery_summary'),
              icon: Icons.bolt_rounded,
              iconColor: colors.tertiary,
              title: ProfileViewModel.lowBatterySummary(notifications),
              subtitle: isLowBatteryOn
                  ? 'Push notification enabled'
                  : 'Low battery alert muted',
              trailing: _PillBadge(
                label: isLowBatteryOn ? 'Active' : 'Off',
                backgroundColor: isLowBatteryOn
                    ? colors.primaryContainer.withValues(alpha: 0.45)
                    : colors.surfaceContainerHighest,
                foregroundColor:
                    isLowBatteryOn ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            _PrefSummaryRow(
              key: const Key('profile_pref_alerts_summary'),
              icon: Icons.notifications_none_rounded,
              iconColor: colors.primary,
              title: ProfileViewModel.alertsSummary(notifications),
              trailing: Text(
                enabledCount == totalTypes ? 'All armed' : 'Custom',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('profile_preferences_btn'),
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: onOpenPreferences,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Preferences  ›'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitMiniTile extends StatelessWidget {
  const _UnitMiniTile({
    super.key,
    required this.badgeText,
    required this.label,
    required this.value,
  });

  final String badgeText;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: colors.primaryContainer.withValues(alpha: 0.5),
            child: Text(
              badgeText,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrefSummaryRow extends StatelessWidget {
  const _PrefSummaryRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: iconColor.withValues(alpha: 0.14),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
