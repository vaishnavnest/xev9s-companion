import 'package:material_ui/material_ui.dart';

class BatteryRangeProgressBar extends StatelessWidget {
  const BatteryRangeProgressBar({
    super.key,
    required this.fraction,
    required this.slideColor,
    required this.gradientColors,
  });

  final double fraction;
  final Color slideColor;
  final List<Color> gradientColors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clampedFraction = fraction.clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        const barHeight = 14.0;
        const thumbSize = 16.0;
        final thumbLeft = (totalWidth * clampedFraction - thumbSize / 2).clamp(
          0.0,
          totalWidth - thumbSize,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: thumbSize,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: barHeight,
                    width: totalWidth,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(barHeight / 2),
                    ),
                  ),
                  if (clampedFraction > 0.0)
                    Container(
                      height: barHeight,
                      width: totalWidth * clampedFraction,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: gradientColors),
                        borderRadius: BorderRadius.circular(barHeight / 2),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(barHeight / 2),
                        child: CustomPaint(painter: _DottedPatternPainter()),
                      ),
                    ),
                  if (clampedFraction > 0.0)
                    Positioned(
                      left: thumbLeft,
                      child: Container(
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.colorScheme.surface,
                          border: Border.all(color: slideColor, width: 3.5),
                          boxShadow: [
                            BoxShadow(
                              color: slideColor.withValues(alpha: 0.35),
                              blurRadius: 4,
                              spreadRadius: 0.5,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [0, 20, 40, 60, 80, 100].map((val) {
                final isAccent = val == 60;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: isAccent ? 2.0 : 1.5,
                      height: isAccent ? 6.0 : 4.0,
                      decoration: BoxDecoration(
                        color: isAccent
                            ? slideColor
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.35,
                              ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$val%',
                      style: TextStyle(
                        fontSize: isAccent ? 11 : 10,
                        fontWeight: isAccent
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isAccent
                            ? slideColor
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        );
      },
    );
  }
}

class _DottedPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;

    const spacing = 8.0;
    final cy = size.height / 2;
    for (double x = 6.0; x < size.width - 4.0; x += spacing) {
      canvas.drawCircle(Offset(x, cy), 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
