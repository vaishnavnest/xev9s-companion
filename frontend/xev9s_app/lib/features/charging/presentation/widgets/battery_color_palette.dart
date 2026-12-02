import 'package:material_ui/material_ui.dart';

/// Color palette configuration for the charging progress bar based on battery percentage.
class BatteryColorPalette {
  const BatteryColorPalette({
    required this.gradientColors,
    required this.glowColor,
    required this.centerTickColor,
    required this.activeTipGlow,
  });

  final List<Color> gradientColors;
  final Color glowColor;
  final Color centerTickColor;
  final Color activeTipGlow;

  /// Resolves the color palette according to the battery percentage:
  /// - <= 20%: Red warning
  /// - 21% - 40%: Amber / Orange caution
  /// - 41% - 75%: Signature Turquoise / Teal healthy
  /// - > 75%: Vibrant Emerald Green high / optimal
  static BatteryColorPalette forPercentage(double batteryPercent, bool isDark) {
    if (batteryPercent <= 20.0) {
      return BatteryColorPalette(
        gradientColors: const [
          Color(0xFFF87171),
          Color(0xFFEF4444),
          Color(0xFFB91C1C),
        ],
        glowColor: const Color(0xFFEF4444),
        centerTickColor: isDark
            ? const Color(0xFFF87171)
            : const Color(0xFFDC2626),
        activeTipGlow: const Color(0xFFFCA5A5),
      );
    } else if (batteryPercent <= 40.0) {
      return BatteryColorPalette(
        gradientColors: const [
          Color(0xFFFBBF24),
          Color(0xFFF59E0B),
          Color(0xFFD97706),
        ],
        glowColor: const Color(0xFFF59E0B),
        centerTickColor: isDark
            ? const Color(0xFFFBBF24)
            : const Color(0xFFD97706),
        activeTipGlow: const Color(0xFFFDE68A),
      );
    } else if (batteryPercent <= 75.0) {
      return BatteryColorPalette(
        gradientColors: const [
          Color(0xFF26D0CE),
          Color(0xFF14B8A6),
          Color(0xFF0F766E),
        ],
        glowColor: const Color(0xFF14B8A6),
        centerTickColor: isDark
            ? const Color(0xFF2DD4BF)
            : const Color(0xFF0D9488),
        activeTipGlow: const Color(0xFF5EEAD4),
      );
    } else {
      return BatteryColorPalette(
        gradientColors: const [
          Color(0xFF34D399),
          Color(0xFF10B981),
          Color(0xFF047857),
        ],
        glowColor: const Color(0xFF10B981),
        centerTickColor: isDark
            ? const Color(0xFF34D399)
            : const Color(0xFF059669),
        activeTipGlow: const Color(0xFFA7F3D0),
      );
    }
  }
}

/// Percentage scale ticks displayed below the charging progress capsule.
class ChargingScaleTicks extends StatelessWidget {
  const ChargingScaleTicks({
    super.key,
    required this.tickColor,
    required this.centerTickColor,
  });

  final Color tickColor;
  final Color centerTickColor;

  @override
  Widget build(BuildContext context) {
    const labels = ['0%', '25%', '50%', '75%', '100%'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: labels.map((label) {
        final isCenter = label == '50%';
        return Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isCenter ? FontWeight.bold : FontWeight.w600,
            color: isCenter ? centerTickColor : tickColor,
          ),
        );
      }).toList(),
    );
  }
}
