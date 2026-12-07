import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../app/widgets/app_notification_banner.dart';
import '../../../../core/utils/validators.dart';
import 'auth_form_widgets.dart';

bool isLoginFormInputValid(String identifier, String password) {
  final emailErr =
      Validators.required(identifier, 'Email') ?? Validators.email(identifier);
  final passwordErr = Validators.required(password, 'Password');
  return emailErr == null && passwordErr == null;
}

class LoginFormFields extends StatelessWidget {
  const LoginFormFields({
    super.key,
    required this.identifierController,
    required this.passwordController,
    required this.passwordFocusNode,
    required this.obscurePassword,
    required this.rememberMe,
    required this.fieldErrors,
    required this.onTogglePassword,
    required this.onRememberChanged,
    required this.onSubmit,
  });

  final TextEditingController identifierController;
  final TextEditingController passwordController;
  final FocusNode passwordFocusNode;
  final bool obscurePassword;
  final bool rememberMe;
  final Map<String, String> fieldErrors;
  final VoidCallback onTogglePassword;
  final ValueChanged<bool> onRememberChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppTheme.accentColor : const Color(0xFF006677);
    final titleColor = isDark ? colorScheme.onSurface : const Color(0xFF0F172A);
    final labelColor = isDark
        ? colorScheme.onSurfaceVariant
        : const Color(0xFF334155);
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 16);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Email',
          style: TextStyle(
            color: labelColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: const Key('login-identifier'),
          controller: identifierController,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: TextStyle(fontSize: 15, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: 'name@example.com',
            prefixIcon: Icons.mail_outline_rounded,
            errorText: fieldErrors['identifier'] ?? fieldErrors['email'],
            focusColorOverride: accent,
            contentPadding: padding,
          ),
          validator: (val) =>
              Validators.required(val, 'Email') ?? Validators.email(val),
          onFieldSubmitted: (_) =>
              FocusScope.of(context).requestFocus(passwordFocusNode),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Password',
              style: TextStyle(
                color: labelColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                showAppNotificationBanner(
                  messenger: ScaffoldMessenger.of(context),
                  title: 'Please contact your administrator to reset password.',
                  icon: Icons.info_outline_rounded,
                );
              },
              child: Text(
                'Forgot Password?',
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: const Key('login-password'),
          controller: passwordController,
          focusNode: passwordFocusNode,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.done,
          style: TextStyle(fontSize: 15, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: '••••••••••',
            prefixIcon: Icons.lock_outline_rounded,
            suffixIcon: AuthPasswordVisibilityButton(
              obscureText: obscurePassword,
              onPressed: onTogglePassword,
            ),
            errorText: fieldErrors['password'],
            focusColorOverride: accent,
            contentPadding: padding,
          ),
          validator: (val) => Validators.required(val, 'Password'),
          onFieldSubmitted: (_) => onSubmit(),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: rememberMe,
                onChanged: (val) => onRememberChanged(val ?? false),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                activeColor: accent,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Remember me',
              style: TextStyle(
                color: isDark ? colorScheme.onSurface : const Color(0xFF1E293B),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
