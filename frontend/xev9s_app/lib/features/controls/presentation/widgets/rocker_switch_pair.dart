import 'package:material_ui/material_ui.dart';

/// Vertical rocker-switch housing with a sliding animated toggle highlight
/// between the top and bottom [FilledButton] controls.
class RockerSwitchPair extends StatelessWidget {
  const RockerSwitchPair({
    super.key,
    required this.activeTop,
    required this.topKey,
    required this.topIcon,
    required this.topLabel,
    required this.topSemantics,
    required this.onTopPressed,
    required this.bottomKey,
    required this.bottomIcon,
    required this.bottomLabel,
    required this.bottomSemantics,
    required this.onBottomPressed,
  });

  final bool activeTop;
  final Key topKey;
  final IconData topIcon;
  final String topLabel;
  final String topSemantics;
  final VoidCallback? onTopPressed;

  final Key bottomKey;
  final IconData bottomIcon;
  final String bottomLabel;
  final String bottomSemantics;
  final VoidCallback? onBottomPressed;

  static const double _halfHeight = 68;
  static const double _totalHeight = _halfHeight * 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final highlightFill = isDark
        ? theme.colorScheme.primary.withValues(alpha: 0.24)
        : theme.colorScheme.primaryContainer.withValues(alpha: 0.65);

    return Container(
      height: _totalHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: activeTop ? Alignment.topCenter : Alignment.bottomCenter,
            child: Container(
              height: _halfHeight,
              decoration: BoxDecoration(
                color: highlightFill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.primary,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
          Column(
            children: [
              _RockerHalfButton(
                buttonKey: topKey,
                icon: topIcon,
                label: topLabel,
                semanticsLabel: topSemantics,
                isHighlighted: activeTop,
                onPressed: onTopPressed,
              ),
              _RockerHalfButton(
                buttonKey: bottomKey,
                icon: bottomIcon,
                label: bottomLabel,
                semanticsLabel: bottomSemantics,
                isHighlighted: !activeTop,
                onPressed: onBottomPressed,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RockerHalfButton extends StatelessWidget {
  const _RockerHalfButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    required this.isHighlighted,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final String semanticsLabel;
  final bool isHighlighted;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = onPressed != null;
    final fgColor = isHighlighted
        ? theme.colorScheme.primary
        : isEnabled
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55);

    return Expanded(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: buttonKey,
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: fgColor,
              disabledForegroundColor: fgColor,
              shadowColor: Colors.transparent,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              scale: isHighlighted ? 1.03 : 0.97,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: fgColor),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: fgColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
