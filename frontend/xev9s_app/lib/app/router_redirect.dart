import '../features/auth/application/auth_controller.dart';

/// Evaluates top-level route redirection based on [authState],
/// [selectedVehicleId], and [matchedLocation].
String? resolveAppRedirect({
  required AuthState authState,
  required String? selectedVehicleId,
  required String matchedLocation,
}) {
  final loc = matchedLocation;

  // 1. Unknown or startup failure -> route to /splash
  if (authState is AuthUnknown || authState is AuthStartupFailed) {
    return loc == '/splash' ? null : '/splash';
  }

  // 2. Unauthenticated -> allow /login, /register, /terms, /privacy, and /help
  if (authState is AuthUnauthenticated) {
    final isAuthRoute =
        loc == '/login' ||
        loc == '/register' ||
        loc == '/terms' ||
        loc == '/privacy' ||
        loc == '/help';
    return isAuthRoute ? null : '/login';
  }

  // 3. Authenticated
  if (authState is AuthAuthenticated) {
    final hasVehicle =
        selectedVehicleId != null && selectedVehicleId.isNotEmpty;
    final isOnAuthOrSplash =
        loc == '/login' || loc == '/register' || loc == '/splash' || loc == '/';

    if (isOnAuthOrSplash) {
      return hasVehicle ? '/home' : '/vehicles';
    }

    if (!hasVehicle) {
      final isAllowedWithoutVehicle =
          loc == '/vehicles' ||
          loc == '/vehicles/add' ||
          loc == '/profile' ||
          loc.startsWith('/profile/') ||
          loc == '/terms' ||
          loc == '/privacy' ||
          loc == '/help';
      if (!isAllowedWithoutVehicle) {
        return '/vehicles';
      }
    }
  }

  return null;
}
