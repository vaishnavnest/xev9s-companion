import 'package:equatable/equatable.dart';

import '../../../core/network/api_exception.dart';
import '../domain/user_summary.dart';

/// Reason why the user is unauthenticated.
enum UnauthenticatedReason { none, sessionExpired }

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
