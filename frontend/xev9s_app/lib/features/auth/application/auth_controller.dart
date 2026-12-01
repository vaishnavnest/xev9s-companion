import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/auth_interceptor.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers.dart';
import '../../../core/storage/token_storage.dart';
import '../../vehicles/data/vehicle_repository.dart';
import '../../vehicles/domain/association_status.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/auth_repository.dart';
import '../domain/user_summary.dart';

/// Reason why the user is unauthenticated.
enum UnauthenticatedReason {
  none,
  sessionExpired,
}

/// Sealed state representation for user authentication lifecycle.
sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the app checks for existing session tokens and profile.
class AuthUnknown extends AuthState {
  const AuthUnknown();
}

/// User is actively authenticated with a valid profile.
class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.user);
  final UserSummary user;

  @override
  List<Object?> get props => [user];
}

/// User is not signed in.
class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated([this.reason = UnauthenticatedReason.none]);
  final UnauthenticatedReason reason;

  @override
  List<Object?> get props => [reason];
}

/// Startup check failed due to network / transient server error.
/// User is NOT logged out. UI shows retry.
class AuthStartupFailed extends AuthState {
  const AuthStartupFailed(this.error);
  final AppError error;

  @override
  List<Object?> get props => [error];
}

/// Controller managing global authentication state and user session.
class AuthController extends Notifier<AuthState> {
  late AuthRepository _authRepository;
  late TokenStorage _tokenStorage;

  @override
  AuthState build() {
    _authRepository = ref.watch(authRepositoryProvider);
    _tokenStorage = ref.watch(tokenStorageProvider);

    // Listen to session expiry events emitted by AuthInterceptor
    ref.listen(sessionExpiredProvider, (previous, next) {
      next.whenData((event) {
        if (event == AuthEvent.unauthenticated) {
          handleSessionExpired();
        }
      });
    });

    // Asynchronously perform startup check
    Future.microtask(() => checkSession());

    return const AuthUnknown();
  }

  /// Verifies stored session by calling GET /users/me.
  Future<void> checkSession() async {
    try {
      final token = await _tokenStorage.getAccessToken();
      if (!ref.mounted) return;
      if (token == null || token.isEmpty) {
        state = const AuthUnauthenticated();
        return;
      }

      final user = await _authRepository.currentUser();
      if (!ref.mounted) return;
      state = AuthAuthenticated(user);
    } on AppError catch (e) {
      if (!ref.mounted) return;
      if (e.code == ApiErrorCode.tokenExpired ||
          e.code == ApiErrorCode.unauthenticated) {
        await _tokenStorage.clearTokens();
        if (ref.mounted) {
          await ref.read(selectedVehicleProvider.notifier).clear();
          state = const AuthUnauthenticated(UnauthenticatedReason.sessionExpired);
        }
      } else {
        // Network error, timeout, or 5xx: DO NOT log out.
        state = AuthStartupFailed(e);
      }
    } catch (_) {
      if (ref.mounted) {
        state = const AuthUnauthenticated();
      }
    }
  }

  /// Logs in with email/identifier and password.
  Future<void> login(String identifier, String password) async {
    try {
      final session = await _authRepository.login(identifier, password);
      try {
        final selectedId = ref.read(selectedVehicleProvider);
        if (selectedId == null || selectedId.isEmpty) {
          final vehicles =
              await ref.read(vehicleRepositoryProvider).listVehicles();
          final associated = vehicles
              .where(
                (v) => v.associationStatus == AssociationStatus.associated,
              )
              .toList();
          if (associated.length == 1 && ref.mounted) {
            await ref
                .read(selectedVehicleProvider.notifier)
                .select(associated.first.vehicleId);
          }
        }
      } catch (_) {
        // Non-fatal: /vehicles handles loading/selection if pre-fetch fails.
      }
      if (!ref.mounted) return;
      state = AuthAuthenticated(session.user);
    } on AppError {
      rethrow;
    }
  }

  /// Registers a new user account.
  Future<void> register(String name, String email, String password) async {
    try {
      final session = await _authRepository.register(name, email, password);
      await ref.read(selectedVehicleProvider.notifier).clear();
      state = AuthAuthenticated(session.user);
    } on AppError {
      rethrow;
    }
  }

  /// Logs out user, clears tokens, clears vehicle selection, and clears cached unit preferences.
  Future<void> logout() async {
    try {
      await _authRepository.logout();
    } finally {
      state = const AuthUnauthenticated(UnauthenticatedReason.none);
      await ref.read(selectedVehicleProvider.notifier).clear();
      await _clearPreferenceCache();
    }
  }

  /// Handles forced session expiry (e.g. from 401 refresh failure).
  Future<void> handleSessionExpired() async {
    if (state is AuthUnauthenticated) return;
    state = const AuthUnauthenticated(UnauthenticatedReason.sessionExpired);
    await _tokenStorage.clearTokens();
    await ref.read(selectedVehicleProvider.notifier).clear();
    await _clearPreferenceCache();
  }

  Future<void> _clearPreferenceCache() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) return;
    await prefs.remove(AppConstants.prefKeyDistanceUnit);
    await prefs.remove(AppConstants.prefKeyTemperatureUnit);
    await prefs.remove(AppConstants.prefKeyLowBatteryThreshold);
  }

  /// Updates the authenticated user's display name in memory.
  void updateUserName(String name) {
    final current = state;
    if (current is AuthAuthenticated) {
      state = AuthAuthenticated(
        UserSummary(
          userId: current.user.userId,
          name: name,
          email: current.user.email,
        ),
      );
    }
  }

  /// Clears one-time session-expired reason once presented to user.
  void consumeSessionExpiredReason() {
    if (state is AuthUnauthenticated &&
        (state as AuthUnauthenticated).reason ==
            UnauthenticatedReason.sessionExpired) {
      state = const AuthUnauthenticated(UnauthenticatedReason.none);
    }
  }
}

/// Provider for [AuthController].
final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
