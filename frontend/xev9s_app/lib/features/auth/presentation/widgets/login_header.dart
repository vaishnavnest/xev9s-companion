import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class LoginBrandHeader extends StatelessWidget {
  const LoginBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTheme.accentColor : const Color(0xFF006677);
    final headingColor = isDark
        ? colorScheme.onSurface
        : const Color(0xFF0B192C);
    final subtitleColor = isDark
        ? colorScheme.onSurfaceVariant
        : const Color(0xFF64748B);

    return Column(
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: isDark
                  ? AppTheme.accentColor.withValues(alpha: 0.14)
                  : const Color(0xFFEBF7F9),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark
                    ? AppTheme.accentColor.withValues(alpha: 0.35)
                    : const Color(0xFFCCEBF0),
                width: 1.5,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.directions_car_rounded, size: 40, color: accent),
                Positioned(
                  bottom: 12,
                  child: Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: isDark ? const Color(0xFF030D11) : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'XEV 9S',
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Welcome Back',
            style: TextStyle(
              color: headingColor,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'Sign in to access your vehicle and connected services',
            textAlign: TextAlign.center,
            style: TextStyle(color: subtitleColor, fontSize: 14, height: 1.4),
          ),
        ),
      ],
    );
  }
}
