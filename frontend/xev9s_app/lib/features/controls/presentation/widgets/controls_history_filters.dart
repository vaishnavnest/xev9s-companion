import 'package:material_ui/material_ui.dart';

import '../../domain/command_status.dart';
import '../../domain/command_type.dart';

/// Filter bar for [ControlsHistoryPage] with command status chips and command
/// type dropdown.
class ControlsHistoryFilters extends StatelessWidget {
  const ControlsHistoryFilters({
    super.key,
    required this.statusFilter,
    required this.typeFilter,
    required this.onStatusChanged,
    required this.onTypeChanged,
  });

  final CommandStatus? statusFilter;
  final CommandType? typeFilter;
  final ValueChanged<CommandStatus?> onStatusChanged;
  final ValueChanged<CommandType?> onTypeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const statusOptions = <(String, CommandStatus?)>[
      ('All', null),
      ('Succeeded', CommandStatus.succeeded),
      ('Failed', CommandStatus.failed),
      ('Timed out', CommandStatus.timedOut),
      ('In progress', CommandStatus.executing),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: theme.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < statusOptions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  FilterChip(
                    label: Text(statusOptions[i].$1),
                    selected: statusFilter == statusOptions[i].$2,
                    onSelected: (_) => onStatusChanged(statusOptions[i].$2),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'Type:',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<CommandType?>(
                key: const Key('command-type-dropdown'),
                value: typeFilter,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: null, child: Text('All Types')),
                  DropdownMenuItem(
                    value: CommandType.lock,
                    child: Text('Lock'),
                  ),
                  DropdownMenuItem(
                    value: CommandType.unlock,
                    child: Text('Unlock'),
                  ),
                  DropdownMenuItem(
                    value: CommandType.startPreconditioning,
                    child: Text('Start climate'),
                  ),
                  DropdownMenuItem(
                    value: CommandType.stopPreconditioning,
                    child: Text('Stop climate'),
                  ),
                ],
                onChanged: onTypeChanged,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
