import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Cockpit-style pill button showing the active vehicle name and chevron.
class VehicleSwitcherPill extends StatelessWidget {
  const VehicleSwitcherPill({
    super.key,
    required this.vehicleName,
    required this.isWide,
    required this.onPressed,
  });

  final String vehicleName;
  final bool isWide;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF07191E) : const Color(0xFFE8F5F5);
    final borderColor = isDark
        ? AppTheme.accentColor.withValues(alpha: 0.40)
        : AppTheme.primaryColor.withValues(alpha: 0.35);
    final accent = isDark ? AppTheme.accentColor : AppTheme.primaryColor;

    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: 'Switch Vehicle ($vehicleName)',
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: isWide ? 220 : 168,
              minHeight: 36,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? 12 : 8,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.12),
                  blurRadius: 6,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.directions_car_rounded,
                  size: isWide ? 18 : 15,
                  color: accent,
                ),
                SizedBox(width: isWide ? 6 : 4),
                Flexible(
                  child: Text(
                    vehicleName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isWide ? 13 : 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                SizedBox(width: isWide ? 4 : 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: isWide ? 16 : 15,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
