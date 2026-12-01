import 'dart:async';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../domain/vehicle_summary.dart';
import '../selected_vehicle_provider.dart';

/// Switches the active vehicle while presenting the Telemetry Handshake HUD
/// modal with the gliding EV silhouette animation.
Future<void> switchVehicleWithHandshake(
  BuildContext context,
  WidgetRef ref,
  VehicleSummary vehicle,
) async {
  final currentId = ref.read(selectedVehicleProvider);
  if (currentId == vehicle.vehicleId) return;

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Vehicle Handshake',
    barrierColor: const Color(0x800B1C30),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, _) => _VehicleHandshakeDialog(
      vehicleName: vehicle.displayName,
      onComplete: () async {
        await ref
            .read(selectedVehicleProvider.notifier)
            .select(vehicle.vehicleId);
        if (dialogCtx.mounted) {
          Navigator.of(dialogCtx).pop();
        }
      },
    ),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(
          CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
  );
}

class _VehicleHandshakeDialog extends StatefulWidget {
  const _VehicleHandshakeDialog({
    required this.vehicleName,
    required this.onComplete,
  });

  final String vehicleName;
  final Future<void> Function() onComplete;

  @override
  State<_VehicleHandshakeDialog> createState() =>
      _VehicleHandshakeDialogState();
}

class _VehicleHandshakeDialogState extends State<_VehicleHandshakeDialog>
    with TickerProviderStateMixin {
  late final AnimationController _glideController;
  late final AnimationController _pulseController;
  double _progress = 0.0;
  int _phase = 0; // 0: negotiating, 1: configuring, 2: activated
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    _glideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);

    _timers.add(
      Timer(const Duration(milliseconds: 280), () {
        if (!mounted) return;
        setState(() {
          _progress = 0.7;
          _phase = 1;
        });
      }),
    );

    _timers.add(
      Timer(const Duration(milliseconds: 850), () {
        if (!mounted) return;
        setState(() {
          _progress = 1.0;
          _phase = 2;
        });
      }),
    );

    _timers.add(
      Timer(const Duration(milliseconds: 1300), () {
        if (!mounted) return;
        widget.onComplete();
      }),
    );
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _glideController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isActivated = _phase == 2;

    final pillText = isActivated ? 'ACTIVATED' : 'VEHICLE HANDSHAKE';
    final titleText = isActivated
        ? widget.vehicleName
        : 'Connecting to ${widget.vehicleName}';
    final subtitleText = switch (_phase) {
      0 => 'Negotiating secure telemetry & pairing systems...',
      1 => 'Configuring drive profile & climate presets...',
      _ => 'Vehicle connection established!',
    };

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            key: const Key('vehicle_handshake_modal'),
            width: 340,
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FadeTransition(
                        opacity: Tween<double>(begin: 0.4, end: 1.0)
                            .animate(_pulseController),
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
                        pillText,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  titleText,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitleText,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                // Gliding EV Stage
                ClipRRect(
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
                        // Horizon line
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
                        // Gliding EV Silhouette
                        AnimatedBuilder(
                          animation: _glideController,
                          builder: (_, _) {
                            final dx = Tween<double>(begin: -170, end: 170)
                                .animate(
                                  CurvedAnimation(
                                    parent: _glideController,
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
                                          const Color(0xFF06B6D4)
                                              .withValues(alpha: 0.45),
                                          Colors.transparent,
                                        ],
                                      ),
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                        right: Radius.circular(12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        // Success badge overlay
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
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: _progress),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOut,
                    builder: (_, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 6,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom-painted aerodynamic EV silhouette matching the Stitch design.
class EvSilhouetteIcon extends StatelessWidget {
  const EvSilhouetteIcon({
    super.key,
    required this.color,
    this.accentColor = const Color(0xFF06B6D4),
    this.width = 40,
    this.height = 24,
  });

  final Color color;
  final Color accentColor;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _EvSilhouettePainter(color: color, accentColor: accentColor),
    );
  }
}

class _EvSilhouettePainter extends CustomPainter {
  const _EvSilhouettePainter({
    required this.color,
    required this.accentColor,
  });

  final Color color;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 72.0;
    final sy = size.height / 38.0;

    final bodyPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * sx.clamp(0.7, 1.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final roof = Path()
      ..moveTo(12 * sx, 26 * sy)
      ..lineTo(15 * sx, 16 * sy)
      ..cubicTo(17 * sx, 12 * sy, 21 * sx, 8 * sy, 28 * sx, 7 * sy)
      ..lineTo(45 * sx, 7 * sy)
      ..cubicTo(53 * sx, 7 * sy, 57 * sx, 10 * sy, 61 * sx, 16 * sy)
      ..lineTo(65 * sx, 24 * sy);
    canvas.drawPath(roof, bodyPaint);

    final bumper = Path()
      ..moveTo(65 * sx, 24 * sy)
      ..cubicTo(67 * sx, 24 * sy, 70 * sx, 26 * sy, 70 * sx, 29 * sy)
      ..lineTo(68 * sx, 31 * sy)
      ..cubicTo(67 * sx, 32 * sy, 64 * sx, 32 * sy, 62 * sx, 32 * sy);
    canvas.drawPath(bumper, bodyPaint);

    final spoiler = Path()
      ..moveTo(6 * sx, 28 * sy)
      ..cubicTo(6 * sx, 24 * sy, 8 * sx, 23 * sy, 12 * sx, 23 * sy)
      ..lineTo(14 * sx, 26 * sy);
    canvas.drawPath(spoiler, bodyPaint);

    canvas.drawLine(
      Offset(22 * sx, 32 * sy),
      Offset(48 * sx, 32 * sy),
      bodyPaint,
    );

    final wheelFill = Paint()
      ..color = color.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;
    final hubFill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    for (final cx in [16.0, 54.0]) {
      final center = Offset(cx * sx, 30 * sy);
      canvas.drawCircle(center, 5.5 * sx, wheelFill);
      canvas.drawCircle(center, 5.5 * sx, bodyPaint);
      canvas.drawCircle(center, 2.0 * sx, hubFill);
    }

    final windowPaint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * sx.clamp(0.7, 1.4)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(28 * sx, 8 * sy),
      Offset(32 * sx, 21 * sy),
      windowPaint,
    );
    canvas.drawLine(
      Offset(43 * sx, 8 * sy),
      Offset(41 * sx, 21 * sy),
      windowPaint,
    );
    canvas.drawLine(
      Offset(29 * sx, 20 * sy),
      Offset(58 * sx, 20 * sy),
      windowPaint,
    );

    final headlightPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * sx.clamp(0.7, 1.4)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(66 * sx, 22 * sy),
      Offset(71 * sx, 23.5 * sy),
      headlightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _EvSilhouettePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accentColor != accentColor;
}
