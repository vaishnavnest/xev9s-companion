import 'package:material_ui/material_ui.dart';

import 'auth_form_widgets.dart';
import 'login_actions_section.dart';
import 'login_form_fields.dart';
import 'login_header.dart';

class LoginFormBody extends StatelessWidget {
  const LoginFormBody({
    super.key,
    required this.formKey,
    required this.hasUserInteracted,
    required this.isSessionExpired,
    required this.generalError,
    required this.identifierController,
    required this.passwordController,
    required this.passwordFocusNode,
    required this.obscurePassword,
    required this.rememberMe,
    required this.isFormValid,
    required this.isLoading,
    required this.fieldErrors,
    required this.onTogglePassword,
    required this.onRememberChanged,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final bool hasUserInteracted;
  final bool isSessionExpired;
  final String? generalError;
  final TextEditingController identifierController;
  final TextEditingController passwordController;
  final FocusNode passwordFocusNode;
  final bool obscurePassword;
  final bool rememberMe;
  final bool isFormValid;
  final bool isLoading;
  final Map<String, String> fieldErrors;
  final VoidCallback onTogglePassword;
  final ValueChanged<bool> onRememberChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
                  const LoginBrandHeader(),
                  const SizedBox(height: 28),
                  if (isSessionExpired) ...[
                    const AuthErrorBanner(
                      message:
                          'Your session has expired. Please sign in again.',
                      icon: Icons.info_outline_rounded,
                      iconSize: 20,
                      verticalPadding: 12,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (generalError != null) ...[
                    AuthErrorBanner(
                      message: generalError!,
                      iconSize: 20,
                      verticalPadding: 12,
                    ),
                    const SizedBox(height: 16),
                  ],
                  LoginFormFields(
                    identifierController: identifierController,
                    passwordController: passwordController,
                    passwordFocusNode: passwordFocusNode,
                    obscurePassword: obscurePassword,
                    rememberMe: rememberMe,
                    fieldErrors: fieldErrors,
                    onTogglePassword: onTogglePassword,
                    onRememberChanged: onRememberChanged,
                    onSubmit: onSubmit,
                  ),
                  const SizedBox(height: 24),
                  LoginSubmitButton(
                    isEnabled: isFormValid && !isLoading,
                    isLoading: isLoading,
                    onPressed: onSubmit,
                  ),
                  const SizedBox(height: 24),
                  LoginRegisterLink(isLoading: isLoading),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
