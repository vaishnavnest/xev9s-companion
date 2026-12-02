import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme_provider.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../notifications/domain/notification_enums.dart';
import '../application/preferences_provider.dart';
import '../domain/preferences.dart';
import 'profile_view_model.dart';
import 'widgets/preferences_bars.dart';
import 'widgets/preferences_body.dart';

/// Preferences screen (`/profile/preferences`, UC-09).
class PreferencesPage extends ConsumerStatefulWidget {
  const PreferencesPage({super.key});

  @override
  ConsumerState<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends ConsumerState<PreferencesPage> {
  Preferences? _saved;
  Preferences? _draft;
  bool _allowLeave = false;

  void _syncFromLoaded(Preferences loaded) {
    if (_saved == null || (_saved != loaded && _draft == _saved)) {
      _saved = loaded;
      _draft = loaded;
    }
  }

  bool get _isDirty =>
      _draft != null &&
      _saved != null &&
      ProfileViewModel.isPreferencesDirty(_draft!, _saved!);

  Future<bool> _confirmDiscard() async {
    if (!_isDirty || _allowLeave) return true;
    final discard = await ConfirmDialog.show(
      context,
      title: 'Discard changes?',
      content: 'You have unsaved preference changes.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      isDestructive: true,
    );
    if (discard && mounted) setState(() => _allowLeave = true);
    return discard;
  }

  Future<void> _handleBack() async {
    if (_isDirty && !_allowLeave) {
      final discard = await _confirmDiscard();
      if (!discard || !mounted) return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/profile');
    }
  }

  void _toggleType(NotificationType type, bool enabled) {
    final current = _draft;
    if (current == null) return;
    final nextTypes = Set<NotificationType>.from(
      current.notifications.enabledTypes,
    );
    enabled ? nextTypes.add(type) : nextTypes.remove(type);
    setState(() {
      _draft = current.copyWith(
        notifications: current.notifications.copyWith(enabledTypes: nextTypes),
      );
    });
  }

  void _setAllTypes(bool enabled) {
    final current = _draft;
    if (current == null) return;
    final nextTypes = enabled
        ? Set<NotificationType>.from(NotificationPreferences.allTypes)
        : <NotificationType>{};
    setState(() {
      _draft = current.copyWith(
        notifications: current.notifications.copyWith(enabledTypes: nextTypes),
      );
    });
  }

  Future<void> _handleSave() async {
    final draft = _draft;
    if (draft == null) return;
    final ok = await ref.read(preferencesProvider.notifier).save(draft);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _saved = draft;
        _draft = draft;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Preferences saved')));
    }
  }

  void _handleDiscard() {
    if (_saved == null) return;
    setState(() => _draft = _saved);
  }

  @override
  Widget build(BuildContext context) {
    final prefsAsync = ref.watch(preferencesProvider);
    final saveState = ref.watch(preferencesSaveStateProvider);
    final themeMode = ref.watch(themeModeProvider);

    return PopScope(
      canPop: !_isDirty || _allowLeave || saveState.isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) {
          context.canPop() ? context.pop() : context.go('/profile');
        }
      },
      child: Scaffold(
        body: AsyncValueView<Preferences>(
          value: prefsAsync,
          onRetry: () => ref.read(preferencesProvider.notifier).retryLoad(),
          data: (loaded) {
            _syncFromLoaded(loaded);
            final draft = _draft!;
            return PreferencesBody(
              draft: draft,
              themeMode: themeMode,
              displayError: saveState.displayError,
              isSaving: saveState.isSaving,
              onBack: _handleBack,
              onRetrySave: _handleSave,
              onThresholdChanged: (val) => setState(() {
                _draft = draft.copyWith(
                  notifications: draft.notifications.copyWith(
                    lowBatteryThresholdPercent: val,
                  ),
                );
              }),
              onDistanceChanged: (unit) => setState(() {
                _draft = draft.copyWith(
                  units: draft.units.copyWith(distance: unit),
                );
              }),
              onTemperatureChanged: (unit) => setState(() {
                _draft = draft.copyWith(
                  units: draft.units.copyWith(temperature: unit),
                );
              }),
              onThemeModeChanged: (mode) =>
                  ref.read(themeModeProvider.notifier).setThemeMode(mode),
              onToggleAllTypes: _setAllTypes,
              onToggleType: _toggleType,
            );
          },
        ),
        bottomNavigationBar: PreferencesBottomBar(
          isDirty: _isDirty,
          canSave: saveState.canSave,
          isSaving: saveState.isSaving,
          onDiscard: _handleDiscard,
          onSave: _handleSave,
        ),
      ),
    );
  }
}
