import 'package:material_ui/material_ui.dart';

import '../../../notifications/domain/notification_enums.dart';
import '../../domain/preferences.dart';
import 'appearance_preferences_card.dart';
import 'low_battery_alert_card.dart';
import 'notification_preferences_card.dart';
import 'preferences_bars.dart';
import 'units_preferences_card.dart';

class PreferencesBody extends StatelessWidget {
  const PreferencesBody({
    super.key,
    required this.draft,
    required this.themeMode,
    required this.displayError,
    required this.isSaving,
    required this.onBack,
    required this.onRetrySave,
    required this.onThresholdChanged,
    required this.onDistanceChanged,
    required this.onTemperatureChanged,
    required this.onThemeModeChanged,
    required this.onToggleAllTypes,
    required this.onToggleType,
  });

  final Preferences draft;
  final ThemeMode themeMode;
  final String? displayError;
  final bool isSaving;
  final VoidCallback onBack;
  final VoidCallback onRetrySave;
  final ValueChanged<int> onThresholdChanged;
  final ValueChanged<DistanceUnit> onDistanceChanged;
  final ValueChanged<TemperatureUnit> onTemperatureChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<bool> onToggleAllTypes;
  final void Function(NotificationType type, bool enabled) onToggleType;

  @override
  Widget build(BuildContext context) {
    final isLowBatteryOn = draft.notifications.enabledTypes.contains(
      NotificationType.lowBattery,
    );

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
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back to Profile'),
                ),
              ),
              if (displayError != null) ...[
                const SizedBox(height: 8),
                PreferencesSaveErrorBanner(
                  errorMessage: displayError!,
                  isSaving: isSaving,
                  onRetry: onRetrySave,
                ),
              ],
              const SizedBox(height: 8),
              LowBatteryAlertCard(
                isLowBatteryOn: isLowBatteryOn,
                thresholdPercent:
                    draft.notifications.lowBatteryThresholdPercent,
                onChanged: onThresholdChanged,
              ),
              const SizedBox(height: 16),
              UnitsPreferencesCard(
                units: draft.units,
                onDistanceChanged: onDistanceChanged,
                onTemperatureChanged: onTemperatureChanged,
              ),
              const SizedBox(height: 16),
              AppearancePreferencesCard(
                themeMode: themeMode,
                onThemeModeChanged: onThemeModeChanged,
              ),
              const SizedBox(height: 16),
              NotificationPreferencesCard(
                enabledTypes: draft.notifications.enabledTypes,
                onToggleAll: onToggleAllTypes,
                onToggleType: onToggleType,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
