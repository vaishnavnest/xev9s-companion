import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../notifications/domain/notification_enums.dart';
import '../application/preferences_provider.dart';
import '../domain/preferences.dart';
import 'profile_view_model.dart';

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
    if (_saved == null) {
      _saved = loaded;
      _draft = loaded;
    } else if (_saved != loaded && _draft == _saved) {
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
    if (discard && mounted) {
      setState(() => _allowLeave = true);
    }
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
    if (enabled) {
      nextTypes.add(type);
    } else {
      nextTypes.remove(type);
    }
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preferences saved')),
      );
    }
  }

  void _handleDiscard() {
    if (_saved == null) return;
    setState(() {
      _draft = _saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefsAsync = ref.watch(preferencesProvider);
    final saveState = ref.watch(preferencesSaveStateProvider);
    final themeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: !_isDirty || _allowLeave || saveState.isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/profile');
          }
        }
      },
      child: Scaffold(
        body: AsyncValueView<Preferences>(
          value: prefsAsync,
          onRetry: () => ref.read(preferencesProvider.notifier).retryLoad(),
          data: (loaded) {
            _syncFromLoaded(loaded);
            final draft = _draft!;
            final isLowBatteryOn = draft.notifications.enabledTypes
                .contains(NotificationType.lowBattery);

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('prefs_back_btn'),
                          onPressed: _handleBack,
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('Back to Profile'),
                        ),
                      ),
                      if (saveState.displayError != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('prefs_save_error_banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  saveState.displayError!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onErrorContainer,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: const Key('prefs_save_retry_btn'),
                                onPressed:
                                    saveState.isSaving ? null : _handleSave,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      // 1. Low-battery alert card
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer
                                          .withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      Icons.battery_charging_full_rounded,
                                      color: colors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Low-battery alert',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Notifies you when battery range drops below this level',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isLowBatteryOn
                                          ? colors.primary
                                          : colors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${draft.notifications.lowBatteryThresholdPercent}%',
                                      key: const Key('prefs_low_battery_value'),
                                      style:
                                          theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isLowBatteryOn
                                            ? colors.onPrimary
                                            : colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Slider(
                                key: const Key('prefs_low_battery_slider'),
                                min: AppConstants.lowBatteryThresholdMin
                                    .toDouble(),
                                max: AppConstants.lowBatteryThresholdMax
                                    .toDouble(),
                                divisions:
                                    (AppConstants.lowBatteryThresholdMax -
                                            AppConstants
                                                .lowBatteryThresholdMin) ~/
                                        AppConstants.lowBatteryThresholdStep,
                                value: draft
                                    .notifications.lowBatteryThresholdPercent
                                    .toDouble(),
                                label:
                                    '${draft.notifications.lowBatteryThresholdPercent}%',
                                onChanged: isLowBatteryOn
                                    ? (val) {
                                        setState(() {
                                          _draft = draft.copyWith(
                                            notifications: draft.notifications
                                                .copyWith(
                                              lowBatteryThresholdPercent:
                                                  val.round(),
                                            ),
                                          );
                                        });
                                      }
                                    : null,
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${AppConstants.lowBatteryThresholdMin}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    '${AppConstants.lowBatteryThresholdDefault}% REC',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    '${AppConstants.lowBatteryThresholdMax}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              if (!isLowBatteryOn) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Enable Low battery alerts below to adjust the threshold.',
                                  key: const Key(
                                    'prefs_low_battery_disabled_note',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 2. Units card
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.tune_rounded,
                                    size: 20,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Units',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    draft.units.distance == DistanceUnit.km
                                        ? 'Metric preferred'
                                        : 'Imperial preferred',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Distance',
                                style: theme.textTheme.labelLarge,
                              ),
                              const SizedBox(height: 8),
                              SegmentedButton<DistanceUnit>(
                                key: const Key('prefs_distance_unit_selector'),
                                segments: const [
                                  ButtonSegment(
                                    value: DistanceUnit.km,
                                    label: Text('Kilometres'),
                                  ),
                                  ButtonSegment(
                                    value: DistanceUnit.miles,
                                    label: Text('Miles'),
                                  ),
                                ],
                                selected: {draft.units.distance},
                                onSelectionChanged: (sel) {
                                  setState(() {
                                    _draft = draft.copyWith(
                                      units: draft.units
                                          .copyWith(distance: sel.first),
                                    );
                                  });
                                },
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Temperature',
                                style: theme.textTheme.labelLarge,
                              ),
                              const SizedBox(height: 8),
                              SegmentedButton<TemperatureUnit>(
                                key:
                                    const Key('prefs_temperature_unit_selector'),
                                segments: const [
                                  ButtonSegment(
                                    value: TemperatureUnit.celsius,
                                    label: Text('Celsius (°C)'),
                                  ),
                                  ButtonSegment(
                                    value: TemperatureUnit.fahrenheit,
                                    label: Text('Fahrenheit (°F)'),
                                  ),
                                ],
                                selected: {draft.units.temperature},
                                onSelectionChanged: (sel) {
                                  setState(() {
                                    _draft = draft.copyWith(
                                      units: draft.units
                                          .copyWith(temperature: sel.first),
                                    );
                                  });
                                },
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${ProfileViewModel.distancePreviewLine(draft.units.distance)}  •  ${ProfileViewModel.temperaturePreviewLine(draft.units.temperature)}',
                                  key: const Key('prefs_units_preview'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 3. Appearance (Theme) card
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.palette_outlined,
                                    size: 20,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Appearance',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    switch (themeMode) {
                                      ThemeMode.system => 'System default',
                                      ThemeMode.light => 'Light',
                                      ThemeMode.dark => 'Dark',
                                    },
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              SegmentedButton<ThemeMode>(
                                key: const Key('prefs_theme_mode_selector'),
                                segments: const [
                                  ButtonSegment(
                                    value: ThemeMode.system,
                                    icon: Icon(
                                      Icons.brightness_auto_outlined,
                                      size: 18,
                                    ),
                                    label: Text('System'),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.light,
                                    icon: Icon(
                                      Icons.wb_sunny_outlined,
                                      size: 18,
                                    ),
                                    label: Text('Light'),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.dark,
                                    icon: Icon(
                                      Icons.nightlight_round,
                                      size: 18,
                                    ),
                                    label: Text('Dark'),
                                  ),
                                ],
                                selected: {themeMode},
                                onSelectionChanged: (sel) {
                                  ref
                                      .read(themeModeProvider.notifier)
                                      .setThemeMode(sel.first);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 4. Notifications card
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.notifications_none_rounded,
                                        size: 20,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Notifications',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton(
                                        key: const Key('prefs_turn_all_on_btn'),
                                        onPressed: () => _setAllTypes(true),
                                        child: const Text('Turn all on'),
                                      ),
                                      TextButton(
                                        key:
                                            const Key('prefs_turn_all_off_btn'),
                                        onPressed: () => _setAllTypes(false),
                                        child: const Text('Turn all off'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (final (category, types)
                                  in ProfileViewModel.notificationGroups) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 12,
                                    bottom: 6,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        ProfileViewModel.groupTitle(category),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.primaryContainer
                                              .withValues(alpha: 0.35),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          ProfileViewModel.groupCountLabel(
                                            draft.notifications.enabledTypes,
                                            types,
                                          ),
                                          key: Key(
                                            'prefs_group_count_${category.wireValue}',
                                          ),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: colors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                for (final type in types)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Material(
                                      color: colors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(12),
                                      clipBehavior: Clip.antiAlias,
                                      child: SwitchListTile(
                                        key: Key(
                                          'prefs_switch_${type.wireValue}',
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        title: Text(
                                          ProfileViewModel
                                              .notificationTypeLabel(type),
                                        ),
                                        value: draft.notifications.enabledTypes
                                            .contains(type),
                                        onChanged: (val) =>
                                            _toggleType(type, val),
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          key: const Key('prefs_discard_btn'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: (_isDirty && !saveState.isSaving)
                              ? _handleDiscard
                              : null,
                          child: const Text('Discard'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          key: const Key('prefs_save_btn'),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: (_isDirty &&
                                  saveState.canSave &&
                                  !saveState.isSaving)
                              ? _handleSave
                              : null,
                          child: saveState.isSaving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Save Changes'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
