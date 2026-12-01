import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../data/preferences_cache.dart';
import '../data/preferences_repository.dart';
import '../domain/preferences.dart';

/// Single source of truth for app-wide display unit settings (NOT auto-disposed).
/// Initialized synchronously from [PreferencesCache] and updated when
/// [preferencesProvider] loads or saves preferences. Falls back to km / celsius.
class UnitPreferencesNotifier extends Notifier<UnitPreferences> {
  @override
  UnitPreferences build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final authState = ref.watch(authControllerProvider);
    if (authState is AuthUnauthenticated) {
      return const UnitPreferences();
    }
    return PreferencesCache(prefs).readUnits();
  }

  void setUnits(UnitPreferences units) {
    state = units;
  }

  void reset() {
    state = const UnitPreferences();
  }
}

final unitPreferencesProvider =
    NotifierProvider<UnitPreferencesNotifier, UnitPreferences>(
  UnitPreferencesNotifier.new,
);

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

/// Manages user preferences (`GET /users/me/preferences`, `PUT /users/me/preferences`)
/// with a local cache for unit settings and low-battery threshold.
class PreferencesNotifier extends AsyncNotifier<Preferences> {
  late PreferencesRepository _repository;
  late PreferencesCache _cache;
  bool _hasLoadedFromServer = false;

  bool get canSave => _hasLoadedFromServer && state.hasValue && !state.hasError;

  @override
  FutureOr<Preferences> build() async {
    _repository = ref.watch(preferencesRepositoryProvider);
    _cache = PreferencesCache(ref.watch(sharedPreferencesProvider));
    _hasLoadedFromServer = false;

    final userId = ref.watch(
      authControllerProvider.select(
        (s) => s is AuthAuthenticated ? s.user.userId : null,
      ),
    );

    if (userId == null) {
      Future.microtask(() {
        if (!ref.mounted) return;
        ref.read(preferencesSaveStateProvider.notifier).reset();
        ref.read(unitPreferencesProvider.notifier).reset();
      });
      return Preferences.defaults();
    }

    // Emit locally cached units first so units are right before the network answers.
    final cachedUnits = _cache.readUnits();
    Future.microtask(() {
      if (!ref.mounted) return;
      ref.read(unitPreferencesProvider.notifier).setUnits(cachedUnits);
      ref.read(preferencesSaveStateProvider.notifier).setCanSave(false);
    });

    return _loadFromServer();
  }

  Future<Preferences> _loadFromServer() async {
    try {
      final prefs = await _repository.getPreferences();
      if (!ref.mounted) return prefs;
      _hasLoadedFromServer = true;
      await _cache.write(prefs);
      if (!ref.mounted) return prefs;
      ref.read(unitPreferencesProvider.notifier).setUnits(prefs.units);
      ref.read(preferencesSaveStateProvider.notifier).setCanSave(true);
      return prefs;
    } catch (e) {
      _hasLoadedFromServer = false;
      if (ref.mounted) {
        Future.microtask(() {
          if (!ref.mounted) return;
          ref.read(preferencesSaveStateProvider.notifier).setCanSave(false);
        });
      }
      rethrow;
    }
  }

  /// Retries loading preferences after an initial GET failure.
  Future<void> retryLoad() async {
    state = const AsyncLoading<Preferences>();
    state = await AsyncValue.guard(() => _loadFromServer());
  }

  /// Replaces preferences on the server via `PUT /users/me/preferences`.
  /// Never saves if the initial GET failed ([canSave] is false).
  /// No optimistic server state: updates state and local cache only on success.
  Future<bool> save(Preferences updated) async {
    if (!canSave) return false;
    final saveNotifier = ref.read(preferencesSaveStateProvider.notifier);
    if (ref.read(preferencesSaveStateProvider).isSaving) return false;

    saveNotifier.setSaving();
    try {
      final saved = await _repository.savePreferences(updated);
      if (!ref.mounted) return false;
      _hasLoadedFromServer = true;
      await _cache.write(saved);
      if (!ref.mounted) return false;
      state = AsyncData(saved);
      ref.read(unitPreferencesProvider.notifier).setUnits(saved.units);
      saveNotifier.setSuccess();
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      saveNotifier.setError(e, canSave: canSave);
      return false;
    }
  }

  /// Clears cached unit/threshold preferences and resets state (called on logout).
  Future<void> resetOnLogout() async {
    _hasLoadedFromServer = false;
    await _cache.clear();
    if (!ref.mounted) return;
    ref.read(unitPreferencesProvider.notifier).reset();
    ref.read(preferencesSaveStateProvider.notifier).reset();
    state = AsyncData(Preferences.defaults());
  }
}

final preferencesProvider =
    AsyncNotifierProvider<PreferencesNotifier, Preferences>(
  PreferencesNotifier.new,
  retry: (_, _) => null,
);

/// Derived provider returning the user's low-battery threshold percentage,
/// falling back to the cached value or [AppConstants.lowBatteryThresholdDefault].
final lowBatteryThresholdProvider = Provider<int>((ref) {
  final prefsAsync = ref.watch(preferencesProvider);
  if (prefsAsync.hasValue && prefsAsync.value != null) {
    return prefsAsync.value!.notifications.lowBatteryThresholdPercent;
  }
  final cached = PreferencesCache(ref.watch(sharedPreferencesProvider))
      .readLowBatteryThreshold();
  return cached ?? AppConstants.lowBatteryThresholdDefault;
});
