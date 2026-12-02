import 'package:material_ui/material_ui.dart';

import 'battery_color_palette.dart';

/// Individual rounded battery segment inside [ChargingProgressBar], supporting
/// partial fills, charging surge highlights, and active-tip pulse effects.
class ChargingProgressSegment extends StatelessWidget {
  const ChargingProgressSegment({
    super.key,
    required this.fillRatio,
    required this.isDark,
    required this.palette,
    this.isCharging = false,
    this.isCurrentCharging = false,
    this.surgeIntensity = 0.0,
    this.breathPulse = 0.0,
  });

  final double fillRatio;
  final bool isDark;
  final BatteryColorPalette palette;
  final bool isCharging;
  final bool isCurrentCharging;
  final double surgeIntensity;
  final double breathPulse;

  @override
  Widget build(BuildContext context) {
    final emptyBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF5F4);
    final emptyBorder = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFDCE6E4);

    final showChargingTeaser =
        isCharging && isCurrentCharging && fillRatio <= 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: double.infinity,
        decoration: BoxDecoration(
          color: showChargingTeaser
              ? Color.lerp(
                  emptyBg,
                  palette.glowColor.withValues(alpha: isDark ? 0.35 : 0.25),
                  0.55 * breathPulse,
                )
              : emptyBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: (isCharging && isCurrentCharging)
                ? Color.lerp(
                    emptyBorder,
                    palette.activeTipGlow,
                    0.85 * breathPulse,
                  )!
                : emptyBorder,
            width: (isCharging && isCurrentCharging) ? 2.0 : 1.0,
          ),
          boxShadow: (isCharging && isCurrentCharging)
              ? [
                  BoxShadow(
                    color: palette.activeTipGlow.withValues(
                      alpha: (isDark ? 0.6 : 0.45) * breathPulse,
                    ),
                    blurRadius: 8 * breathPulse,
                    spreadRadius: 1 * breathPulse,
                  ),
                ]
              : null,
        ),
        child: fillRatio <= 0.0
            ? null
            : FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fillRatio.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _buildGradientColors(),
                      stops: const [0.0, 0.45, 1.0],
                    ),
                    boxShadow: [_buildFillGlow()],
                  ),
                ),
              ),
      ),
    );
  }

  List<Color> _buildGradientColors() {
    if (!isCharging) return palette.gradientColors;
    final tipBoost = isCurrentCharging ? 0.35 * breathPulse : 0.0;
    final midBoost = isCurrentCharging ? 0.25 * breathPulse : 0.0;
    return [
      Color.lerp(
        palette.gradientColors[0],
        Colors.white,
        (surgeIntensity * 0.75 + tipBoost).clamp(0.0, 1.0),
      )!,
      Color.lerp(
        palette.gradientColors[1],
        palette.activeTipGlow,
        (surgeIntensity * 0.8 + midBoost).clamp(0.0, 1.0),
      )!,
      Color.lerp(
        palette.gradientColors[2],
        palette.gradientColors[1],
        (surgeIntensity * 0.6).clamp(0.0, 1.0),
      )!,
    ];
  }

  BoxShadow _buildFillGlow() {
    final baseAlpha = isDark ? 0.5 : 0.35;
    final activeAlpha = isDark ? 0.95 : 0.85;
    return BoxShadow(
      color: isCharging
          ? Color.lerp(
              palette.glowColor.withValues(alpha: baseAlpha),
              palette.activeTipGlow.withValues(alpha: activeAlpha),
              (surgeIntensity * 1.3 +
                      (isCurrentCharging ? 0.5 * breathPulse : 0.0))
                  .clamp(0.0, 1.0),
            )!
          : palette.glowColor.withValues(alpha: baseAlpha),
      blurRadius: isCharging
          ? 3.0 +
                8.0 * surgeIntensity +
                (isCurrentCharging ? 5.0 * breathPulse : 0.0)
          : 3.0,
      spreadRadius: isCharging
          ? 1.0 * surgeIntensity + (isCurrentCharging ? 0.8 * breathPulse : 0.0)
          : 0.0,
      offset: const Offset(0, 1),
    );
  }
}
