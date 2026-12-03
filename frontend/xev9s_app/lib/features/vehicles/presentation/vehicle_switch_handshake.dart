import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/vehicle_summary.dart';
import '../selected_vehicle_provider.dart';
import 'widgets/vehicle_handshake_dialog.dart';

export 'widgets/ev_silhouette_icon.dart';

/// Switches the active vehicle while presenting the Telemetry Handshake HUD
/// modal with the gliding EV silhouette animation.
Future<void> switchVehicleWithHandshake(
  BuildContext context,
  WidgetRef ref,
  VehicleSummary vehicle,
) async {
  final currentId = ref.read(selectedVehicleProvider);
  if (currentId == vehicle.vehicleId) return;

  final completed = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Vehicle Handshake',
    barrierColor: const Color(0x800B1C30),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, _) => VehicleHandshakeDialog(
      vehicleName: vehicle.displayName,
      onComplete: () async {
        if (dialogCtx.mounted) {
          Navigator.of(dialogCtx).pop(true);
        }
      },
    ),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: 0.94,
          end: 1.0,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );

  if (completed == true) {
    await ref
        .read(selectedVehicleProvider.notifier)
        .select(vehicle.vehicleId);
  }
}
