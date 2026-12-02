import 'package:material_ui/material_ui.dart';

import '../../domain/charging_schedule.dart';
import '../../domain/day_of_week.dart';
import 'schedule_day_selector.dart';
import 'schedule_summary_and_actions.dart';
import 'schedule_time_picker_row.dart';

Future<void> presentScheduleEditor(BuildContext context, Widget child) {
  final isDesktop = MediaQuery.of(context).size.width >= 720;
  if (isDesktop) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: child,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: child,
    ),
  );
}

class ScheduleEditorForm extends StatelessWidget {
  const ScheduleEditorForm({
    super.key,
    required this.enabled,
    required this.startTime,
    required this.endTime,
    required this.selectedDays,
    required this.isOvernight,
    required this.isSaving,
    required this.summary,
    required this.validationError,
    required this.errorMessage,
    required this.showDelete,
    required this.canSave,
    required this.onClose,
    required this.onEnabledChanged,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onSelectWeekdays,
    required this.onSelectAllDays,
    required this.onToggleDay,
    required this.onDelete,
    required this.onSave,
  });

  final bool enabled;
  final ScheduleTime startTime;
  final ScheduleTime endTime;
  final Set<DayOfWeek> selectedDays;
  final bool isOvernight;
  final bool isSaving;
  final String summary;
  final String? validationError;
  final String? errorMessage;
  final bool showDelete;
  final bool canSave;
  final VoidCallback onClose;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final VoidCallback onSelectWeekdays;
  final VoidCallback onSelectAllDays;
  final void Function(DayOfWeek day, bool selected) onToggleDay;
  final VoidCallback onDelete;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Charging Schedule',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: onClose),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('schedule_enable_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable Schedule'),
            subtitle: Text(
              enabled
                  ? 'Vehicle will charge within this recurring window'
                  : 'Schedule is paused',
              style: theme.textTheme.bodySmall,
            ),
            value: enabled,
            onChanged: isSaving ? null : onEnabledChanged,
          ),
          const Divider(),
          const SizedBox(height: 8),
          ScheduleTimePickerRow(
            startTime: startTime,
            endTime: endTime,
            isOvernight: isOvernight,
            isSaving: isSaving,
            onPickStart: onPickStart,
            onPickEnd: onPickEnd,
          ),
          const SizedBox(height: 16),
          ScheduleDaySelector(
            selectedDays: selectedDays,
            isSaving: isSaving,
            onSelectWeekdays: onSelectWeekdays,
            onSelectAllDays: onSelectAllDays,
            onToggleDay: onToggleDay,
          ),
          const SizedBox(height: 16),
          ScheduleSummaryAndActions(
            summary: summary,
            validationError: validationError,
            errorMessage: errorMessage,
            showDelete: showDelete,
            canSave: canSave,
            isSaving: isSaving,
            onDelete: onDelete,
            onSave: onSave,
          ),
        ],
      ),
    );
  }
}
