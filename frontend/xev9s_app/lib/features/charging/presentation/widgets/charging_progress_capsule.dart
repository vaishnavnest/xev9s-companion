import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'battery_color_palette.dart';
import 'charging_progress_segment.dart';

/// Recessed capsule track displaying 10 battery segments and an optional
/// target charge percentage marker.
class ChargingProgressCapsule extends StatelessWidget {
  const ChargingProgressCapsule({
    super.key,
    required this.batteryPercent,
    required this.clampedBattery,
    required this.targetFraction,
    required this.height,
    required this.isCharging,
    required this.isDark,
    required this.palette,
    required this.surgeHead,
    required this.breathPulse,
  });

  final double? batteryPercent;
  final double clampedBattery;
  final double? targetFraction;
  final double height;
  final bool isCharging;
  final bool isDark;
  final BatteryColorPalette palette;
  final double surgeHead;
  final double breathPulse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const segmentCount = 10;
    const segmentGap = 5.0;

    final capsuleBg = isDark
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
        : const Color(0xFFE9F1F0);
    final capsuleBorder = isDark
        ? theme.colorScheme.outlineVariant.withValues(alpha: 0.35)
        : const Color(0xFFD4E2E0);
    final targetMarkerColor = isDark
        ? const Color(0xFF2DD4BF)
        : const Color(0xFF0F766E);
    final currentChargingIndex = (clampedBattery / 10.0).floor().clamp(0, 9);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final fraction = targetFraction;
        final targetX = fraction != null ? totalWidth * fraction : null;

        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: height,
              padding: const EdgeInsets.symmetric(
                horizontal: 7.0,
                vertical: 6.0,
              ),
              decoration: BoxDecoration(
                color: capsuleBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isCharging
                      ? Color.lerp(
                          capsuleBorder,
                          palette.activeTipGlow.withValues(
                            alpha: isDark ? 0.8 : 0.65,
                          ),
                          breathPulse,
                        )!
                      : capsuleBorder,
                  width: isCharging ? 2.0 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isCharging
                        ? palette.glowColor.withValues(
                            alpha:
                                (isDark ? 0.35 : 0.2) *
                                (0.6 + 0.4 * breathPulse),
                          )
                        : Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: isCharging ? 12 : 4,
                    spreadRadius: isCharging ? 1.0 : 0.0,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: List.generate(segmentCount, (index) {
                  final fillRatio = _segmentFillRatio(index);
                  final surgeDistance = (index - surgeHead).abs();
                  final surgeIntensity =
                      (isCharging && fillRatio > 0.0 && surgeDistance < 1.6)
                      ? math.cos((surgeDistance / 1.6) * (math.pi / 2))
                      : 0.0;
                  final isCurrentCharging =
                      isCharging &&
                      index == currentChargingIndex &&
                      clampedBattery < 100.0;

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: index < segmentCount - 1 ? segmentGap : 0.0,
                      ),
                      child: ChargingProgressSegment(
                        fillRatio: fillRatio,
                        isDark: isDark,
                        palette: palette,
                        isCharging: isCharging,
                        isCurrentCharging: isCurrentCharging,
                        surgeIntensity: surgeIntensity,
                        breathPulse: breathPulse,
                      ),
                    ),
                  );
                }),
              ),
            ),
            if (targetX != null)
              Positioned(
                left: (targetX - 2.5).clamp(0.0, totalWidth - 5.0),
                child: Container(
                  key: const Key('target_marker'),
                  width: 5,
                  height: height + 8,
                  decoration: BoxDecoration(
                    color: targetMarkerColor,
                    borderRadius: BorderRadius.circular(2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.5 : 0.3,
                        ),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  double _segmentFillRatio(int index) {
    if (batteryPercent == null) return 0.0;
    final segmentStart = index * 10.0;
    final segmentEnd = (index + 1) * 10.0;
    if (clampedBattery >= segmentEnd) return 1.0;
    if (clampedBattery > segmentStart) {
      return (clampedBattery - segmentStart) / 10.0;
    }
    return 0.0;
  }
}
