import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'vehicle_handshake_stage.dart';

/// Modal dialog presenting the animated EV telemetry handshake during a
/// vehicle switch.
class VehicleHandshakeDialog extends StatefulWidget {
  const VehicleHandshakeDialog({
    super.key,
    required this.vehicleName,
    required this.onComplete,
  });

  final String vehicleName;
  final Future<void> Function() onComplete;

  @override
  State<VehicleHandshakeDialog> createState() => _VehicleHandshakeDialogState();
}

class _VehicleHandshakeDialogState extends State<VehicleHandshakeDialog>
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
              border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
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
                VehicleHandshakeStatusPill(
                  pulseController: _pulseController,
                  label: pillText,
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
                VehicleHandshakeStage(
                  glideController: _glideController,
                  isActivated: isActivated,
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
