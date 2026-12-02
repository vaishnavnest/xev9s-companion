import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';

/// Mutation and capability state for [PreferencesNotifier].
class PreferencesSaveState extends Equatable {
  const PreferencesSaveState({
    this.isSaving = false,
    this.canSave = false,
    this.error,
  });

  final bool isSaving;
  final bool canSave;
  final Object? error;

  String? get displayError {
    final err = error;
    if (err == null) return null;
    if (err is AppError) return err.displayMessage;
    return err.toString();
  }

  PreferencesSaveState copyWith({
    bool? isSaving,
    bool? canSave,
    Object? error,
    bool clearError = false,
  }) {
    return PreferencesSaveState(
      isSaving: isSaving ?? this.isSaving,
      canSave: canSave ?? this.canSave,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [isSaving, canSave, error];
}

class PreferencesSaveStateNotifier extends Notifier<PreferencesSaveState> {
  @override
  PreferencesSaveState build() => const PreferencesSaveState();

  void setCanSave(bool canSave) {
    state = state.copyWith(canSave: canSave);
  }

  void setSaving() {
    state = state.copyWith(isSaving: true, clearError: true);
  }

  void setSuccess() {
    state = const PreferencesSaveState(isSaving: false, canSave: true);
  }

  void setError(Object error, {required bool canSave}) {
    state = PreferencesSaveState(
      isSaving: false,
      canSave: canSave,
      error: error,
    );
  }

  void reset() {
    state = const PreferencesSaveState();
  }
}

final preferencesSaveStateProvider =
    NotifierProvider<PreferencesSaveStateNotifier, PreferencesSaveState>(
      PreferencesSaveStateNotifier.new,
    );
