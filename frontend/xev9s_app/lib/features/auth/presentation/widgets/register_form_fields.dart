import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/validators.dart';
import 'auth_form_widgets.dart';

bool isRegisterFormInputValid({
  required String name,
  required String email,
  required String password,
  required String confirmPassword,
  required bool agreedToTerms,
}) {
  final nameErr =
      Validators.required(name, 'Full name') ??
      Validators.maxLength(
        name,
        AppConstants.maxNameLength,
        fieldName: 'Full name',
      );
  final emailErr =
      Validators.required(email, 'Email') ?? Validators.email(email);
  final passwordErr =
      Validators.required(password, 'Password') ??
      Validators.minLength(
        password,
        AppConstants.minPasswordLength,
        fieldName: 'Password',
      );
  final confirmErr = Validators.matches(
    password,
    confirmPassword,
    'Passwords do not match.',
  );
  return nameErr == null &&
      emailErr == null &&
      passwordErr == null &&
      confirmErr == null &&
      agreedToTerms;
}

class RegisterFormFields extends StatelessWidget {
  const RegisterFormFields({
    super.key,
    required this.nameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.emailFocusNode,
    required this.passwordFocusNode,
    required this.confirmPasswordFocusNode,
    required this.obscurePassword,
    required this.obscureConfirm,
    required this.fieldErrors,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSubmit,
  });

  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final FocusNode emailFocusNode;
  final FocusNode passwordFocusNode;
  final FocusNode confirmPasswordFocusNode;
  final bool obscurePassword;
  final bool obscureConfirm;
  final Map<String, String> fieldErrors;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = isDark
        ? theme.colorScheme.onSurface
        : const Color(0xFF0F172A);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AuthFieldLabel('FULL NAME'),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key('register-name'),
          controller: nameController,
          textInputAction: TextInputAction.next,
          style: TextStyle(fontSize: 14, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: 'e.g. Alex Vance',
            prefixIcon: Icons.person_outline_rounded,
            errorText: fieldErrors['name'],
          ),
          validator: (val) =>
              Validators.required(val, 'Full name') ??
              Validators.maxLength(
                val,
                AppConstants.maxNameLength,
                fieldName: 'Full name',
              ),
          onFieldSubmitted: (_) =>
              FocusScope.of(context).requestFocus(emailFocusNode),
        ),
        const SizedBox(height: 8),
        const AuthFieldLabel('EMAIL'),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key('register-email'),
          controller: emailController,
          focusNode: emailFocusNode,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: TextStyle(fontSize: 14, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: 'name@example.com',
            prefixIcon: Icons.mail_outline_rounded,
            errorText: fieldErrors['email'],
          ),
          validator: (val) =>
              Validators.required(val, 'Email') ?? Validators.email(val),
          onFieldSubmitted: (_) =>
              FocusScope.of(context).requestFocus(passwordFocusNode),
        ),
        const SizedBox(height: 8),
        const AuthFieldLabel('PASSWORD'),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key('register-password'),
          controller: passwordController,
          focusNode: passwordFocusNode,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          style: TextStyle(fontSize: 14, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: 'Create a password',
            prefixIcon: Icons.lock_outline_rounded,
            helperText: 'Must be at least 8 characters',
            suffixIcon: AuthPasswordVisibilityButton(
              obscureText: obscurePassword,
              onPressed: onTogglePassword,
            ),
            errorText: fieldErrors['password'],
          ),
          validator: (val) =>
              Validators.required(val, 'Password') ??
              Validators.minLength(
                val,
                AppConstants.minPasswordLength,
                fieldName: 'Password',
              ),
          onFieldSubmitted: (_) =>
              FocusScope.of(context).requestFocus(confirmPasswordFocusNode),
        ),
        const SizedBox(height: 8),
        const AuthFieldLabel('CONFIRM PASSWORD'),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key('register-confirm'),
          controller: confirmPasswordController,
          focusNode: confirmPasswordFocusNode,
          obscureText: obscureConfirm,
          textInputAction: TextInputAction.done,
          style: TextStyle(fontSize: 14, color: titleColor),
          decoration: buildAuthInputDecoration(
            theme: theme,
            hintText: 'Re-enter your password',
            prefixIcon: Icons.lock_outline_rounded,
            suffixIcon: AuthPasswordVisibilityButton(
              obscureText: obscureConfirm,
              onPressed: onToggleConfirm,
            ),
          ),
          validator: (val) => Validators.matches(
            passwordController.text,
            val,
            'Passwords do not match.',
          ),
          onFieldSubmitted: (_) => onSubmit(),
        ),
      ],
    );
  }
}
