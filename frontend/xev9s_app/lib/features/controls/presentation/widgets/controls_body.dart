import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../../../shared/widgets/confirm_dialog.dart';
import '../../../../shared/widgets/stale_banner.dart';
import '../../../vehicles/domain/vehicle_status.dart';
import '../../application/command_session.dart';
import '../../application/command_tracker_provider.dart';
import '../../domain/command_type.dart';
import '../controls_view_model.dart';
import '../providers/control_availability_provider.dart';
import 'active_command_card.dart';
import 'controls_banners.dart';
import 'controls_fob_card.dart';
import 'vehicle_state_card.dart';

class ControlsBody extends ConsumerWidget {
  const ControlsBody({
    super.key,
    required this.vehicleId,
    required this.status,
  });

  final String vehicleId;
  final VehicleStatus status;

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    CommandType type,
  ) async {
    final config = ControlsViewModel.confirmConfigFor(type);
    final confirmed = await ConfirmDialog.show(
      context,
      title: config.title,
      content: config.message,
      confirmLabel: config.confirmLabel,
    );

    if (confirmed) {
      await ref.read(commandTrackerProvider.notifier).submit(vehicleId, type);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(controlAvailabilityProvider);
    final trackerMap = ref.watch(commandTrackerProvider);
    final session = trackerMap[vehicleId] ?? const CommandSession();

    final isOffline =
        status.connectivity == VehicleConnectivity.offline ||
        status.vehicleState == VehicleState.offline;

    final isCommandActive =
        session.phase == CommandPhase.submitting ||
        session.phase == CommandPhase.tracking;
    final activeType =
        session.command?.commandType ?? session.lastAttemptedType;

    final isLockUpdating =
        isCommandActive &&
        (activeType == CommandType.lock || activeType == CommandType.unlock);
    final isClimateUpdating =
        isCommandActive &&
        (activeType == CommandType.startPreconditioning ||
            activeType == CommandType.stopPreconditioning);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        final stateCard = VehicleStateCard(
          status: status,
          isLockUpdating: isLockUpdating,
          isClimateUpdating: isClimateUpdating,
        );

        final controlsCard = ControlsFobCard(
          status: status,
          availability: availability,
          isOffline: isOffline,
          isCommandActive: isCommandActive,
          onAction: (type) => _handleAction(context, ref, type),
        );

        final activeCard = session.phase != CommandPhase.idle
            ? ActiveCommandCard(
                session: session,
                vehicleId: vehicleId,
                onRetry: () =>
                    ref.read(commandTrackerProvider.notifier).retry(vehicleId),
                onConfirmRetry: () => ref
                    .read(commandTrackerProvider.notifier)
                    .confirmUnconfirmedRetry(vehicleId),
                onDismiss: () => ref
                    .read(commandTrackerProvider.notifier)
                    .dismiss(vehicleId),
                onManualPoll: () => ref
                    .read(commandTrackerProvider.notifier)
                    .refreshTrackedCommand(vehicleId),
                onRetryStatusRefresh: () => ref
                    .read(commandTrackerProvider.notifier)
                    .retryVehicleStatusRefresh(vehicleId),
              )
            : const SizedBox.shrink();

        final errorBanner =
            (session.error != null && session.phase == CommandPhase.idle)
            ? CommandErrorBanner(
                error: session.error!,
                onDismiss: () => ref
                    .read(commandTrackerProvider.notifier)
                    .dismiss(vehicleId),
              )
            : const SizedBox.shrink();

        const historyLink = ViewCommandHistoryButton();

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                if (isOffline) const StaleBanner(),
                errorBanner,
                if (isWide) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            stateCard,
                            const SizedBox(height: 12),
                            activeCard,
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          children: [
                            controlsCard,
                            const SizedBox(height: 24),
                            historyLink,
                          ],
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  stateCard,
                  const SizedBox(height: 12),
                  activeCard,
                  controlsCard,
                  const SizedBox(height: 28),
                  historyLink,
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
