import 'package:material_ui/material_ui.dart';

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
  const _EvSilhouettePainter({required this.color, required this.accentColor});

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
