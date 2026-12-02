import 'package:material_ui/material_ui.dart';

import '../../domain/day_of_week.dart';

class ScheduleDaySelector extends StatelessWidget {
  const ScheduleDaySelector({
    super.key,
    required this.selectedDays,
    required this.isSaving,
    required this.onSelectWeekdays,
    required this.onSelectAllDays,
    required this.onToggleDay,
  });

  final Set<DayOfWeek> selectedDays;
  final bool isSaving;
  final VoidCallback onSelectWeekdays;
  final VoidCallback onSelectAllDays;
  final void Function(DayOfWeek day, bool selected) onToggleDay;

  static const List<DayOfWeek> _daysList = [
    DayOfWeek.mon,
    DayOfWeek.tue,
    DayOfWeek.wed,
    DayOfWeek.thu,
    DayOfWeek.fri,
    DayOfWeek.sat,
    DayOfWeek.sun,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Days of Week',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: isSaving ? null : onSelectWeekdays,
                  child: const Text('Weekdays'),
                ),
                TextButton(
                  onPressed: isSaving ? null : onSelectAllDays,
                  child: const Text('Every day'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _daysList.map((day) {
            final isSelected = selectedDays.contains(day);
            return FilterChip(
              key: Key('day_chip_${day.wireValue}'),
              label: Text(day.shortName),
              selected: isSelected,
              onSelected: isSaving ? null : (s) => onToggleDay(day, s),
            );
          }).toList(),
        ),
      ],
    );
  }
}
