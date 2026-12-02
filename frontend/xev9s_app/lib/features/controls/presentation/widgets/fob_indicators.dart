import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class PulsingSignalDot extends StatelessWidget {
  const PulsingSignalDot({
    super.key,
    required this.isOffline,
    required this.isTransmitting,
  });

  final bool isOffline;
  final bool isTransmitting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor = isOffline
        ? AppTheme.errorColor
        : isTransmitting
        ? AppTheme.warningColor
        : theme.colorScheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      width: isTransmitting ? 11 : 9,
      height: isTransmitting ? 11 : 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: baseColor,
        boxShadow: [
          BoxShadow(
            color: baseColor.withValues(alpha: isTransmitting ? 0.65 : 0.4),
            blurRadius: isTransmitting ? 10 : 4,
            spreadRadius: isTransmitting ? 2 : 0.5,
          ),
        ],
      ),
    );
  }
}

class FobIndicatorBars extends StatelessWidget {
  const FobIndicatorBars({super.key, required this.isTransmitting});

  final bool isTransmitting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inactive = theme.colorScheme.outlineVariant;
    final active = theme.colorScheme.primary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 18,
          height: 3.5,
          decoration: BoxDecoration(
            color: isTransmitting ? active.withValues(alpha: 0.5) : inactive,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: isTransmitting ? 34 : 26,
          height: 3.5,
          decoration: BoxDecoration(
            color: isTransmitting ? active : inactive,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 18,
          height: 3.5,
          decoration: BoxDecoration(
            color: isTransmitting ? active.withValues(alpha: 0.5) : inactive,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}
