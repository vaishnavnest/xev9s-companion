import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class LoginSubmitButton extends StatelessWidget {
  const LoginSubmitButton({
    super.key,
    required this.isEnabled,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isEnabled;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryCta = isDark ? AppTheme.accentColor : const Color(0xFF005F73);
    final primaryCtaFg = isDark ? const Color(0xFF030D11) : Colors.white;

    return SizedBox(
      height: 52,
      child: FilledButton(
        key: const Key('login-submit'),
        onPressed: isEnabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: primaryCta,
          foregroundColor: primaryCtaFg,
          disabledBackgroundColor: primaryCta.withValues(alpha: 0.35),
          disabledForegroundColor: primaryCtaFg.withValues(alpha: 0.7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: isLoading ? 0 : 3,
          shadowColor: primaryCta.withValues(alpha: 0.35),
        ),
        child: isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: primaryCtaFg,
                ),
              )
            : const Text(
                'Sign In',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
      ),
    );
  }
}

class LoginRegisterLink extends StatelessWidget {
  const LoginRegisterLink({super.key, required this.isLoading});

  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryCta = isDark ? AppTheme.accentColor : const Color(0xFF005F73);
    final bodyColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF475569);

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          "Don't have an account? ",
          style: TextStyle(color: bodyColor, fontSize: 14),
        ),
        TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: isLoading ? null : () => context.go('/register'),
          child: Text(
            'Register',
            style: TextStyle(
              color: primaryCta,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}
