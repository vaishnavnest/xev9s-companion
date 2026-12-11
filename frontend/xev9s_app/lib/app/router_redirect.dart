import '../features/auth/application/auth_controller.dart';

/// Evaluates top-level route redirection based on [authState],
/// [selectedVehicleId], [matchedLocation], and optional [uri] (used to
/// preserve deep links across the `/splash` startup check).
String? resolveAppRedirect({
  required AuthState authState,
  required String? selectedVehicleId,
  required String matchedLocation,
  Uri? uri,
}) {
  final loc = matchedLocation;

  // 1. Unknown or startup failure -> route to /splash, preserving deep-link target
  if (authState is AuthUnknown || authState is AuthStartupFailed) {
    if (loc == '/splash') return null;
    if (uri != null && _isPreservableTarget(uri)) {
      return Uri(
        path: '/splash',
        queryParameters: {'from': uri.toString()},
      ).toString();
    }
    return '/splash';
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
      if (loc == '/splash') {
        final preserved = _extractPreservedTarget(uri);
        if (preserved != null) {
          final preservedPath = Uri.tryParse(preserved)?.path ?? '';
          if (hasVehicle || _isAllowedWithoutVehicle(preservedPath)) {
            return preserved;
          }
          return '/vehicles';
        }
      }
      return hasVehicle ? '/home' : '/vehicles';
    }

    if (!hasVehicle && !_isAllowedWithoutVehicle(loc)) {
      return '/vehicles';
    }
  }

  return null;
}

bool _isAuthOrSplashPath(String path) =>
    path == '/login' || path == '/register' || path == '/splash' || path == '/';

bool _isAllowedWithoutVehicle(String path) =>
    path == '/vehicles' ||
    path == '/vehicles/add' ||
    path == '/profile' ||
    path.startsWith('/profile/') ||
    path == '/terms' ||
    path == '/privacy' ||
    path == '/help';

bool _isPreservableTarget(Uri uri) =>
    !uri.hasScheme &&
    !uri.hasAuthority &&
    uri.path.startsWith('/') &&
    !uri.path.startsWith('//') &&
    !_isAuthOrSplashPath(uri.path);

String? _extractPreservedTarget(Uri? uri) {
  final raw = uri?.queryParameters['from'];
  if (raw == null || raw.isEmpty) return null;
  final parsed = Uri.tryParse(raw);
  if (parsed == null || !_isPreservableTarget(parsed)) return null;
  return parsed.toString();
}
