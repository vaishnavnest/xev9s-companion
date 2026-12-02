import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../charging_display_helpers.dart';
import '../providers/charging_view_provider.dart';
import 'charging_card_theme.dart';
import 'schedule_editor_sheet.dart';
import 'target_slider_sheet.dart';

class ChargingTargetCard extends StatelessWidget {
  const ChargingTargetCard({super.key, required this.data});

  final ChargingViewState data;

  @override
  Widget build(BuildContext context) {
    return _ChargingActionCard(
      icon: Icons.tune,
      title: 'Charging Target',
      subtitle: data.targetPercent != null
          ? 'Target set to ${data.targetPercent}%.'
          : 'No charge limit set.',
      buttonKey: const Key('edit_target_button'),
      buttonLabel: 'Edit target',
      onPressed: () {
        TargetSliderSheet.show(
          context,
          initialTarget: data.targetPercent,
          currentBatteryPercent: data.batteryPercent,
          isVehicleOffline: data.isOffline,
        );
      },
    );
  }
}

class ChargingScheduleCard extends StatelessWidget {
  const ChargingScheduleCard({super.key, required this.data});

  final ChargingViewState data;

  @override
  Widget build(BuildContext context) {
    final palette = ChargingCardPalette.of(Theme.of(context));
    final schedule = data.schedule;
    final hasSchedule = schedule != null && schedule.enabled;
    final summary = ChargingDisplayHelpers.formatScheduleSummary(schedule);

    return _ChargingActionCard(
      icon: Icons.access_time,
      title: 'Scheduled Charging',
      subtitle: summary,
      subtitleKey: const Key('schedule_summary_text'),
      subtitleColor: hasSchedule ? palette.primaryText : palette.secondaryText,
      buttonKey: const Key('edit_schedule_button'),
      buttonLabel: hasSchedule ? 'Edit schedule' : 'Set schedule',
      onPressed: () {
        ScheduleEditorSheet.show(
          context,
          initialSchedule: schedule,
          isVehicleOffline: data.isOffline,
        );
      },
    );
  }
}

class ChargingHistoryCard extends StatelessWidget {
  const ChargingHistoryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return _ChargingActionCard(
      title: 'Charging History',
      subtitle: 'Review previous charge logs and power telemetry',
      buttonKey: const Key('view_history_button'),
      buttonLabel: 'View history',
      onPressed: () => context.go('/charging/sessions'),
    );
  }
}

class _ChargingActionCard extends StatelessWidget {
  const _ChargingActionCard({
    this.icon,
    required this.title,
    required this.subtitle,
    this.subtitleKey,
    this.subtitleColor,
    required this.buttonKey,
    required this.buttonLabel,
    required this.onPressed,
  });

  final IconData? icon;
  final String title;
  final String subtitle;
  final Key? subtitleKey;
  final Color? subtitleColor;
  final Key buttonKey;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = ChargingCardPalette.of(Theme.of(context));

    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: palette.primaryText,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          key: subtitleKey,
          style: TextStyle(
            fontSize: 13,
            color: subtitleColor ?? palette.secondaryText,
          ),
        ),
      ],
    );

    return Card(
      elevation: 0,
      color: palette.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: palette.cardBorder,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: icon != null
                  ? Row(
                      children: [
                        Icon(icon, color: palette.accentTeal, size: 24),
                        const SizedBox(width: 14),
                        Expanded(child: textColumn),
                      ],
                    )
                  : textColumn,
            ),
            const SizedBox(width: 12),
            FilledButton(
              key: buttonKey,
              style: FilledButton.styleFrom(
                backgroundColor: palette.buttonBg,
                foregroundColor: palette.buttonFg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                elevation: 0,
              ),
              onPressed: onPressed,
              child: Text(
                buttonLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.buttonFg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
