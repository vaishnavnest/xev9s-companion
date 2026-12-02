import 'package:material_ui/material_ui.dart';

import 'app_map_controller.dart';

/// Floating map controls overlay providing re-centre, zoom in, and zoom out
/// actions bound to [controller].
class AppMapControlsOverlay extends StatelessWidget {
  const AppMapControlsOverlay({
    super.key,
    required this.controller,
    required this.recenterTarget,
  });

  final AppMapController controller;
  final LatLng recenterTarget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isPanned = !controller.isAutoFollow;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MapControlButton(
              label: 'Re-centre map',
              icon: Icons.my_location_rounded,
              iconSize: 22,
              elevation: isPanned ? 4 : 2,
              backgroundColor: isPanned
                  ? theme.colorScheme.primary
                  : theme.colorScheme.surface,
              iconColor: isPanned
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
              onTap: () => controller.recenter(recenterTarget),
            ),
            const SizedBox(height: 12),
            _MapControlButton(
              label: 'Zoom in',
              icon: Icons.add_rounded,
              iconSize: 24,
              elevation: 2,
              backgroundColor: theme.colorScheme.surface,
              iconColor: theme.colorScheme.onSurface,
              onTap: controller.zoomIn,
            ),
            const SizedBox(height: 8),
            _MapControlButton(
              label: 'Zoom out',
              icon: Icons.remove_rounded,
              iconSize: 24,
              elevation: 2,
              backgroundColor: theme.colorScheme.surface,
              iconColor: theme.colorScheme.onSurface,
              onTap: controller.zoomOut,
            ),
          ],
        );
      },
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.label,
    required this.icon,
    required this.iconSize,
    required this.elevation,
    required this.backgroundColor,
    required this.iconColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final double iconSize;
  final double elevation;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: Tooltip(
        message: label,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Material(
            shape: const CircleBorder(),
            elevation: elevation,
            color: backgroundColor,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(
                child: Icon(icon, size: iconSize, color: iconColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
