import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/error_view.dart';
import '../application/auth_controller.dart';
import 'widgets/splash_animated_content.dart';

export '../../../shared/widgets/xev_logo.dart' show XevEmblemVector, XevAppLogo;

/// Splash page presented on initial application startup.
/// Features the official Mahindra XEV 9S Companion brand mark floating cleanly
/// over an ambient background matching the app's electric teal theme,
/// with a smooth breathing animation.
class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF030D11)
          : const Color(0xFFF9FBFC),
      body: switch (authState) {
        AuthStartupFailed(:final error) => ErrorView(
          title: "Couldn't load your account",
          message: error.displayMessage,
          error: error,
          showRetry: true,
          onRetry: () =>
              ref.read(authControllerProvider.notifier).checkSession(),
        ),
        _ => const SplashAnimatedContent(),
      },
    );
  }
}
