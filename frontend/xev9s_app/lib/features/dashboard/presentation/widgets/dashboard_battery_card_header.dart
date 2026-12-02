import 'package:material_ui/material_ui.dart';

import '../../../vehicles/domain/vehicle_status.dart';
import '../dashboard_view_model.dart';

class BatteryCardColors {
  const BatteryCardColors({
    required this.dotColor,
    required this.chipTextColor,
    required this.chipBg,
    required this.slideColor,
    required this.slideGradient,
  });

  final Color dotColor;
  final Color chipTextColor;
  final Color chipBg;
  final Color slideColor;
  final List<Color> slideGradient;

  factory BatteryCardColors.resolve(ThemeData theme, DashboardViewModel vm) {
    final isCritical =
        vm.status.battery?.percent != null &&
        vm.status.battery!.percent! <= 10.0;
    final (
      dotColor,
      chipTextColor,
      chipBg,
    ) = switch (vm.effectiveBatteryLevel) {
      BatteryLevel.normal => (
        Colors.green.shade800,
        Colors.green.shade800,
        Colors.green.shade50,
      ),
      BatteryLevel.warning => (
        Colors.amber.shade900,
        Colors.amber.shade900,
        Colors.amber.shade50,
      ),
      BatteryLevel.unavailable || BatteryLevel.unknown => (
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.surfaceContainerHighest,
      ),
    };
    final slideColor = switch (vm.effectiveBatteryLevel) {
      BatteryLevel.normal || BatteryLevel.unknown => theme.colorScheme.primary,
      BatteryLevel.warning =>
        isCritical ? Colors.red.shade600 : Colors.amber.shade700,
      BatteryLevel.unavailable => Colors.grey.shade400,
    };
    final slideGradient = switch (vm.effectiveBatteryLevel) {
      BatteryLevel.normal || BatteryLevel.unknown => [
        theme.colorScheme.primary.withValues(alpha: 0.8),
        theme.colorScheme.primary,
      ],
      BatteryLevel.warning =>
        isCritical
            ? [const Color(0xFFEF4444), const Color(0xFFB91C1C)]
            : [const Color(0xFFFBBF24), const Color(0xFFD97706)],
      BatteryLevel.unavailable => [Colors.grey.shade300, Colors.grey.shade500],
    };
    return BatteryCardColors(
      dotColor: dotColor,
      chipTextColor: chipTextColor,
      chipBg: chipBg,
      slideColor: slideColor,
      slideGradient: slideGradient,
    );
  }
}

class DashboardBatteryCardHeader extends StatelessWidget {
  const DashboardBatteryCardHeader({
    super.key,
    required this.vm,
    required this.colors,
  });

  final DashboardViewModel vm;
  final BatteryCardColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.slideColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Icon(
                    Icons.battery_charging_full_rounded,
                    size: 22,
                    color: colors.slideColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Battery & Range',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: colors.chipBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                vm.effectiveBatteryLevel == BatteryLevel.normal
                    ? 'NORMAL'
                    : vm.batteryLevelLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: colors.chipTextColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
