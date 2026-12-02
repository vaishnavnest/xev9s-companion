import 'package:material_ui/material_ui.dart';

import '../../domain/charging_schedule.dart';

class ScheduleTimePickerRow extends StatelessWidget {
  const ScheduleTimePickerRow({
    super.key,
    required this.startTime,
    required this.endTime,
    required this.isOvernight,
    required this.isSaving,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final ScheduleTime startTime;
  final ScheduleTime endTime;
  final bool isOvernight;
  final bool isSaving;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('start_time_button'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: isSaving ? null : onPickStart,
                child: Column(
                  children: [
                    Text('Start Time', style: theme.textTheme.labelSmall),
                    const SizedBox(height: 4),
                    Text(
                      startTime.toApi(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                key: const Key('end_time_button'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: isSaving ? null : onPickEnd,
                child: Column(
                  children: [
                    Text('End Time', style: theme.textTheme.labelSmall),
                    const SizedBox(height: 4),
                    Text(
                      endTime.toApi(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (isOvernight) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.nightlight_round,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Ends the next day',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
