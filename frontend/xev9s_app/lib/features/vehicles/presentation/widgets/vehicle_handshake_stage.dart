import 'package:material_ui/material_ui.dart';

import 'ev_silhouette_icon.dart';

/// Pulsing status pill shown at the top of the vehicle handshake dialog.
class VehicleHandshakeStatusPill extends StatelessWidget {
  const VehicleHandshakeStatusPill({
    super.key,
    required this.pulseController,
    required this.label,
  });

  final AnimationController pulseController;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween<double>(
              begin: 0.4,
              end: 1.0,
            ).animate(pulseController),
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFF06B6D4),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated gliding EV stage and activation confirmation overlay displayed
/// inside the vehicle handshake modal.
class VehicleHandshakeStage extends StatelessWidget {
  const VehicleHandshakeStage({
    super.key,
    required this.glideController,
    required this.isActivated,
  });

  final AnimationController glideController;
  final bool isActivated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 96,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colors.surfaceContainerLow,
              colors.primaryContainer.withValues(alpha: 0.35),
            ],
          ),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.4),
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: Container(
                height: 1.5,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Color(0xFF06B6D4),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: glideController,
              builder: (_, _) {
                final dx = Tween<double>(begin: -170, end: 170)
                    .animate(
                      CurvedAnimation(
                        parent: glideController,
                        curve: Curves.easeOutCubic,
                      ),
                    )
                    .value;
                return Transform.translate(
                  offset: Offset(dx, -2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EvSilhouetteIcon(
                        color: colors.primary,
                        accentColor: const Color(0xFF06B6D4),
                        width: 88,
                        height: 46,
                      ),
                      Container(
                        width: 28,
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF06B6D4).withValues(alpha: 0.45),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            AnimatedOpacity(
              opacity: isActivated ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 240),
              child: Container(
                color: colors.surface.withValues(alpha: 0.94),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: colors.primary,
                      child: Icon(
                        Icons.check,
                        color: colors.onPrimary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Vehicle Synced & Active',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
