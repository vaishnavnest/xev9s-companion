import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

InputDecoration buildAuthInputDecoration({
  required ThemeData theme,
  required String hintText,
  required IconData prefixIcon,
  Widget? suffixIcon,
  String? helperText,
  String? errorText,
  Color? focusColorOverride,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 8,
  ),
}) {
  final isDark = theme.brightness == Brightness.dark;
  final colorScheme = theme.colorScheme;
  final focusColor =
      focusColorOverride ??
      (isDark ? AppTheme.accentColor : const Color(0xFF00ACC1));
  final borderColor = isDark
      ? colorScheme.outlineVariant
      : const Color(0xFFE2E8F0);
  final errorBorderColor = isDark ? colorScheme.error : const Color(0xFFEF4444);
  final mutedColor = isDark
      ? colorScheme.onSurfaceVariant
      : const Color(0xFF64748B);

  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: isDark
          ? colorScheme.onSurfaceVariant.withValues(alpha: 0.7)
          : const Color(0xFF94A3B8),
      fontSize: 14,
    ),
    errorMaxLines: 2,
    filled: true,
    fillColor: isDark ? colorScheme.surfaceContainerLow : Colors.white,
    prefixIcon: Icon(prefixIcon, color: mutedColor, size: 20),
    suffixIcon: suffixIcon,
    helperText: helperText,
    helperStyle: helperText != null
        ? TextStyle(color: mutedColor, fontSize: 11)
        : null,
    contentPadding: contentPadding,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: focusColor, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: errorBorderColor),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: errorBorderColor, width: 1.5),
    ),
    errorText: errorText,
  );
}

class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF334155);

    return Text(
      text,
      style: TextStyle(
        color: labelColor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
      ),
    );
  }
}

class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({
    super.key,
    required this.message,
    this.icon = Icons.error_outline_rounded,
    this.iconSize = 18,
    this.verticalPadding = 10,
  });

  final String message;
  final IconData icon;
  final double iconSize;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final errorBg = isDark
        ? colorScheme.errorContainer.withValues(alpha: 0.35)
        : const Color(0xFFFEF2F2);
    final errorBorder = isDark
        ? colorScheme.error.withValues(alpha: 0.5)
        : const Color(0xFFFECACA);
    final errorIconColor = isDark ? colorScheme.error : const Color(0xFFDC2626);
    final errorTextColor = isDark
        ? colorScheme.onErrorContainer
        : const Color(0xFF991B1B);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: verticalPadding),
      decoration: BoxDecoration(
        color: errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: errorBorder),
      ),
      child: Row(
        children: [
          Icon(icon, size: iconSize, color: errorIconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: errorTextColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthPasswordVisibilityButton extends StatelessWidget {
  const AuthPasswordVisibilityButton({
    super.key,
    required this.obscureText,
    required this.onPressed,
  });

  final bool obscureText;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final subtitleColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF64748B);

    return IconButton(
      icon: Icon(
        obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: subtitleColor,
        size: 20,
      ),
      tooltip: obscureText ? 'Show password' : 'Hide password',
      onPressed: onPressed,
    );
  }
}
