import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/application/vehicles_controller.dart';
import '../../vehicles/domain/vehicle_summary.dart';
import '../../vehicles/presentation/vehicle_switch_handshake.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/preferences_provider.dart';
import '../application/profile_provider.dart';
import '../domain/preferences.dart';
import '../domain/user_profile.dart';
import 'widgets/profile_account_card.dart';
import 'widgets/profile_preferences_card.dart';
import 'widgets/profile_vehicles_card.dart';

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
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: 'Email copied',
        icon: Icons.copy_rounded,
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

    final notifPrefs =
        prefsAsync.asData?.value.notifications ??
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
                      ProfileAccountCard(
                        profile: profile,
                        vehicleCount: vehicles.length,
                        onCopyEmail: () => _copyEmail(context, profile.email),
                        onEditProfile: () => context.go('/profile/edit'),
                      ),
                      const SizedBox(height: 16),
                      ProfileVehiclesCard(
                        vehicles: vehicles,
                        selectedVehicleId: selectedVehicleId,
                        onSelectVehicle: (vehicle) =>
                            switchVehicleWithHandshake(context, ref, vehicle),
                        onAddVehicle: () => context.push('/vehicles/add'),
                        onManageVehicles: () => context.go('/vehicles'),
                      ),
                      const SizedBox(height: 16),
                      ProfilePreferencesCard(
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
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .error,
                              side: BorderSide(
                                color: Theme.of(context).colorScheme.error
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
