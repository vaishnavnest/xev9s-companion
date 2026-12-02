import 'package:material_ui/material_ui.dart';

import 'auth_form_widgets.dart';
import 'register_actions_section.dart';
import 'register_form_fields.dart';
import 'register_terms_row.dart';

class RegisterFormBody extends StatelessWidget {
  const RegisterFormBody({
    super.key,
    required this.formKey,
    required this.hasUserInteracted,
    required this.generalError,
    required this.nameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.emailFocusNode,
    required this.passwordFocusNode,
    required this.confirmPasswordFocusNode,
    required this.obscurePassword,
    required this.obscureConfirm,
    required this.agreedToTerms,
    required this.isFormValid,
    required this.isLoading,
    required this.fieldErrors,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onAgreedChanged,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final bool hasUserInteracted;
  final String? generalError;
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final FocusNode emailFocusNode;
  final FocusNode passwordFocusNode;
  final FocusNode confirmPasswordFocusNode;
  final bool obscurePassword;
  final bool obscureConfirm;
  final bool agreedToTerms;
  final bool isFormValid;
  final bool isLoading;
  final Map<String, String> fieldErrors;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final ValueChanged<bool> onAgreedChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headingColor = isDark
        ? theme.colorScheme.onSurface
        : const Color(0xFF0B192C);
    final subtitleColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF64748B);

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: formKey,
              autovalidateMode: hasUserInteracted
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create Account',
                    style: TextStyle(
                      color: headingColor,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sign up to connect and manage your XEV 9S.',
                    style: TextStyle(color: subtitleColor, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  if (generalError != null) ...[
                    AuthErrorBanner(message: generalError!),
                    const SizedBox(height: 12),
                  ],
                  RegisterFormFields(
                    nameController: nameController,
                    emailController: emailController,
                    passwordController: passwordController,
                    confirmPasswordController: confirmPasswordController,
                    emailFocusNode: emailFocusNode,
                    passwordFocusNode: passwordFocusNode,
                    confirmPasswordFocusNode: confirmPasswordFocusNode,
                    obscurePassword: obscurePassword,
                    obscureConfirm: obscureConfirm,
                    fieldErrors: fieldErrors,
                    onTogglePassword: onTogglePassword,
                    onToggleConfirm: onToggleConfirm,
                    onSubmit: onSubmit,
                  ),
                  const SizedBox(height: 12),
                  RegisterTermsRow(
                    agreedToTerms: agreedToTerms,
                    onChanged: onAgreedChanged,
                  ),
                  const SizedBox(height: 16),
                  RegisterSubmitButton(
                    isEnabled: isFormValid && !isLoading,
                    isLoading: isLoading,
                    onPressed: onSubmit,
                  ),
                  const SizedBox(height: 16),
                  RegisterSignInLink(isLoading: isLoading),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
