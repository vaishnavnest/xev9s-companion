import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../application/auth_controller.dart';
import 'widgets/login_form_body.dart';
import 'widgets/login_form_fields.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _rememberMe = true;
  String? _generalError;
  Map<String, String> _fieldErrors = {};
  bool _hasUserInteracted = false;
  bool _isClearingPassword = false;

  @override
  void initState() {
    super.initState();
    _identifierController.addListener(_onFieldChanged);
    _passwordController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (_isClearingPassword) return;
    setState(() {
      _generalError = null;
      _fieldErrors = {};
    });
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _clearPasswordSafely() {
    _isClearingPassword = true;
    _passwordController.clear();
    _isClearingPassword = false;
  }

  Future<void> _submit() async {
    setState(() => _hasUserInteracted = true);
    if (!_formKey.currentState!.validate() || _isLoading) return;

    setState(() {
      _isLoading = true;
      _generalError = null;
      _fieldErrors = {};
    });

    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(
            _identifierController.text,
            _passwordController.text,
            rememberMe: _rememberMe,
          );
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _generalError = e.displayMessage;
        _fieldErrors = e.fieldErrors;
      });
      _clearPasswordSafely();
    } on TokenStorageException catch (e) {
      if (!mounted) return;
      setState(() => _generalError = e.message);
      _clearPasswordSafely();
    } catch (e) {
      if (!mounted) return;
      setState(() => _generalError = 'Something went wrong: $e');
      _clearPasswordSafely();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isSessionExpired =
        authState is AuthUnauthenticated &&
        authState.reason == UnauthenticatedReason.sessionExpired;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = isDark ? colorScheme.onSurface : const Color(0xFF0F172A);
    final bodyColor = isDark
        ? colorScheme.onSurfaceVariant
        : const Color(0xFF475569);

    return Scaffold(
      backgroundColor: isDark
          ? theme.scaffoldBackgroundColor
          : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: titleColor,
          ),
          onPressed: () {
            if (context.canPop()) context.pop();
          },
        ),
        title: Text(
          'Sign In',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: titleColor,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Tooltip(
                message: 'Help & Support',
                child: Material(
                  color: isDark
                      ? colorScheme.surfaceContainerHighest
                      : const Color(0xFFF1F5F9),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => context.push('/help'),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(
                        Icons.help_outline_rounded,
                        size: 20,
                        color: bodyColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: LoginFormBody(
        formKey: _formKey,
        hasUserInteracted: _hasUserInteracted,
        isSessionExpired: isSessionExpired,
        generalError: _generalError,
        identifierController: _identifierController,
        passwordController: _passwordController,
        passwordFocusNode: _passwordFocusNode,
        obscurePassword: _obscurePassword,
        rememberMe: _rememberMe,
        isFormValid: isLoginFormInputValid(
          _identifierController.text,
          _passwordController.text,
        ),
        isLoading: _isLoading,
        fieldErrors: _fieldErrors,
        onTogglePassword: () =>
            setState(() => _obscurePassword = !_obscurePassword),
        onRememberChanged: (val) => setState(() => _rememberMe = val),
        onSubmit: _submit,
      ),
    );
  }
}
