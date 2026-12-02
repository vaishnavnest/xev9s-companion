import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile.dart';

/// Mutation state for profile name updates.
class ProfileSaveState extends Equatable {
  const ProfileSaveState({
    this.isSaving = false,
    this.error,
    this.fieldErrors = const {},
  });

  final bool isSaving;
  final Object? error;
  final Map<String, String> fieldErrors;

  String? get displayError {
    final err = error;
    if (err == null) return null;
    if (err is AppError) return err.displayMessage;
    return err.toString();
  }

  @override
  List<Object?> get props => [isSaving, error, fieldErrors];
}

class ProfileSaveStateNotifier extends Notifier<ProfileSaveState> {
  @override
  ProfileSaveState build() => const ProfileSaveState();

  void setSaving() {
    state = const ProfileSaveState(isSaving: true);
  }

  void setSuccess() {
    state = const ProfileSaveState();
  }

  void setError(Object error) {
    state = ProfileSaveState(
      isSaving: false,
      error: error,
      fieldErrors: error is AppError ? error.fieldErrors : const {},
    );
  }

  void clear() {
    state = const ProfileSaveState();
  }
}

final profileSaveStateProvider =
    NotifierProvider<ProfileSaveStateNotifier, ProfileSaveState>(
      ProfileSaveStateNotifier.new,
    );

/// Manages the authenticated user's profile (`GET /users/me`, `PATCH /users/me`).
class ProfileNotifier extends AsyncNotifier<UserProfile> {
  late ProfileRepository _repository;

  @override
  FutureOr<UserProfile> build() async {
    _repository = ref.watch(profileRepositoryProvider);
    final userId = ref.watch(
      authControllerProvider.select(
        (s) => s is AuthAuthenticated ? s.user.userId : null,
      ),
    );
    if (userId == null) {
      throw StateError('Not authenticated');
    }
    return _repository.getProfile();
  }

  /// Refreshes profile while preserving existing data (no spinner flash).
  Future<void> refresh() async {
    // ignore: invalid_use_of_internal_member
    state = const AsyncLoading<UserProfile>().copyWithPrevious(state);
    state = await AsyncValue.guard(() => _repository.getProfile());
  }

  /// Updates the user's display name via `PATCH /users/me`.
  /// No optimistic update: updates profile state and [AuthController] only on success.
  Future<bool> updateName(String name) async {
    final saveNotifier = ref.read(profileSaveStateProvider.notifier);
    if (ref.read(profileSaveStateProvider).isSaving) return false;
    saveNotifier.setSaving();

    try {
      final updated = await _repository.updateName(name);
      if (!ref.mounted) return false;
      state = AsyncData(updated);
      ref.read(authControllerProvider.notifier).updateUserName(updated.name);
      saveNotifier.setSuccess();
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      saveNotifier.setError(e);
      return false;
    }
  }

  void clearSaveError() {
    ref.read(profileSaveStateProvider.notifier).clear();
  }
}

final profileProvider = AsyncNotifierProvider<ProfileNotifier, UserProfile>(
  ProfileNotifier.new,
  retry: (_, _) => null,
);
