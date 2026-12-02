import 'package:material_ui/material_ui.dart';

import '../../../vehicles/domain/vehicle_status.dart';

class ChargingCardPalette {
  const ChargingCardPalette({
    required this.cardBg,
    required this.cardBorder,
    required this.primaryText,
    required this.secondaryText,
    required this.accentTeal,
    required this.buttonBg,
    required this.buttonFg,
    required this.dividerColor,
  });

  final Color cardBg;
  final BorderSide cardBorder;
  final Color primaryText;
  final Color secondaryText;
  final Color accentTeal;
  final Color buttonBg;
  final Color buttonFg;
  final Color dividerColor;

  factory ChargingCardPalette.of(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return ChargingCardPalette(
      cardBg: isDark
          ? theme.colorScheme.surfaceContainer
          : const Color(0xFFF4F9F8),
      cardBorder: isDark
          ? BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
              width: 1,
            )
          : const BorderSide(color: Color(0xFFE4EFEB), width: 1),
      primaryText: isDark
          ? theme.colorScheme.onSurface
          : const Color(0xFF0A2540),
      secondaryText: isDark
          ? theme.colorScheme.onSurfaceVariant
          : const Color(0xFF64748B),
      accentTeal: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
      buttonBg: isDark ? const Color(0xFF134E4A) : const Color(0xFFCEEFEA),
      buttonFg: isDark ? const Color(0xFF5EEAD4) : const Color(0xFF004D40),
      dividerColor: isDark
          ? theme.colorScheme.outlineVariant.withValues(alpha: 0.35)
          : const Color(0xFFE2EBE9),
    );
  }
}

class ChargingStatusChipStyle {
  const ChargingStatusChipStyle({
    required this.bg,
    required this.fg,
    required this.border,
    required this.dotColor,
  });

  final Color bg;
  final Color fg;
  final Color border;
  final Color dotColor;

  factory ChargingStatusChipStyle.resolve(
    ChargingState state,
    bool isDark,
    ThemeData theme,
  ) {
    switch (state) {
      case ChargingState.charging:
        return ChargingStatusChipStyle(
          bg: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.6)
              : const Color(0xFFE6FDF4),
          fg: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
          border: isDark
              ? const Color(0xFF059669).withValues(alpha: 0.6)
              : const Color(0xFFA7F3D0),
          dotColor: isDark ? const Color(0xFF34D399) : const Color(0xFF10B981),
        );
      case ChargingState.completed:
        return ChargingStatusChipStyle(
          bg: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.8)
              : const Color(0xFFD1FAE5),
          fg: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46),
          border: isDark
              ? const Color(0xFF10B981).withValues(alpha: 0.7)
              : const Color(0xFF6EE7B7),
          dotColor: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669),
        );
      case ChargingState.connected:
        return ChargingStatusChipStyle(
          bg: isDark
              ? const Color(0xFF1E3A5F).withValues(alpha: 0.6)
              : const Color(0xFFEFF6FF),
          fg: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
          border: isDark
              ? const Color(0xFF2563EB).withValues(alpha: 0.5)
              : const Color(0xFFBFDBFE),
          dotColor: isDark ? const Color(0xFF60A5FA) : const Color(0xFF3B82F6),
        );
      case ChargingState.paused:
        return ChargingStatusChipStyle(
          bg: isDark
              ? const Color(0xFF451A03).withValues(alpha: 0.6)
              : const Color(0xFFFFFBEB),
          fg: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
          border: isDark
              ? const Color(0xFFD97706).withValues(alpha: 0.5)
              : const Color(0xFFFDE68A),
          dotColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B),
        );
      case ChargingState.interrupted:
        return ChargingStatusChipStyle(
          bg: isDark
              ? const Color(0xFF450A0A).withValues(alpha: 0.6)
              : const Color(0xFFFEF2F2),
          fg: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
          border: isDark
              ? const Color(0xFFDC2626).withValues(alpha: 0.5)
              : const Color(0xFFFECACA),
          dotColor: isDark ? const Color(0xFFF87171) : const Color(0xFFEF4444),
        );
      case ChargingState.notConnected:
      case ChargingState.unknown:
        return ChargingStatusChipStyle(
          bg: isDark
              ? theme.colorScheme.surfaceContainerHighest
              : const Color(0xFFF1F5F9),
          fg: isDark
              ? theme.colorScheme.onSurfaceVariant
              : const Color(0xFF475569),
          border: isDark
              ? theme.colorScheme.outlineVariant.withValues(alpha: 0.4)
              : const Color(0xFFE2E8F0),
          dotColor: isDark
              ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7)
              : const Color(0xFF94A3B8),
        );
    }
  }
}
