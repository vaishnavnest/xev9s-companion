import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../vehicles/domain/vehicle_status.dart';
import '../charging_display_helpers.dart';
import '../providers/charging_view_provider.dart';
import 'charging_card_theme.dart';
import 'charging_metric_widgets.dart';
import 'charging_progress_bar.dart';

class ChargingStatusBatteryCard extends StatelessWidget {
  const ChargingStatusBatteryCard({
    super.key,
    required this.data,
    required this.displayDuration,
  });

  final ChargingViewState data;
  final int? displayDuration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final palette = ChargingCardPalette.of(theme);
    final statusStyle = ChargingStatusChipStyle.resolve(
      data.state,
      isDark,
      theme,
    );
    final scheduledMessage = ChargingDisplayHelpers.scheduledStartMessage(
      state: data.state,
      powerKw: data.powerKw,
      schedule: data.schedule,
    );

    return Card(
      elevation: 0,
      color: palette.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: palette.cardBorder,
      ),
      child: Padding(
        padding: const EdgeInsets.all(22.0),
        child: Opacity(
          opacity: data.isOffline ? 0.65 : 1.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Container(
                    key: const Key('charging_status_chip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusStyle.bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: statusStyle.border, width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: statusStyle.dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            ChargingDisplayHelpers.stateLabel(data.state),
                            style: TextStyle(
                              color: statusStyle.fg,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (data.currentSessionId != null)
                    TextButton.icon(
                      key: const Key('current_session_link'),
                      icon: Icon(
                        Icons.open_in_new,
                        size: 14,
                        color: palette.accentTeal,
                      ),
                      label: Text(
                        'Current session',
                        style: TextStyle(
                          color: palette.accentTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () {
                        context.go(
                          '/charging/sessions/${data.currentSessionId}',
                        );
                      },
                    ),
                ],
              ),
              if (scheduledMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('scheduled_start_message'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.accentTeal.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: palette.accentTeal.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: palette.accentTeal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          scheduledMessage,
                          style: TextStyle(
                            color: palette.primaryText,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  ChargingHeadlineMetric(
                    label: 'Battery',
                    value: ChargingDisplayHelpers.formatBattery(
                      data.batteryPercent,
                    ),
                    valueKey: const Key('battery_percent_text'),
                    fontSize: 38,
                    letterSpacing: -0.5,
                    palette: palette,
                    alignment: CrossAxisAlignment.start,
                  ),
                  ChargingHeadlineMetric(
                    label: 'Target',
                    value: data.targetPercent != null
                        ? '${data.targetPercent}%'
                        : '-',
                    valueKey: const Key('target_percent_text'),
                    fontSize: data.targetPercent != null ? 32 : 28,
                    palette: palette,
                    alignment: CrossAxisAlignment.end,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ChargingProgressBar(
                batteryPercent: data.batteryPercent,
                targetPercent: data.targetPercent,
                isCharging: data.state == ChargingState.charging,
              ),
              const SizedBox(height: 20),
              Divider(color: palette.dividerColor, height: 1, thickness: 1),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: ChargingFooterMetric(
                      label: 'Charging Power',
                      value: ChargingDisplayHelpers.formatPower(data.powerKw),
                      valueKey: const Key('charging_power_text'),
                      palette: palette,
                    ),
                  ),
                  Container(height: 36, width: 1, color: palette.dividerColor),
                  Expanded(
                    child: ChargingFooterMetric(
                      label: 'Session Duration',
                      value: ChargingDisplayHelpers.formatDuration(
                        displayDuration,
                      ),
                      valueKey: const Key('charging_duration_text'),
                      palette: palette,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
