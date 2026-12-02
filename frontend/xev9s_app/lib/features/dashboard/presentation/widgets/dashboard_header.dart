import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../dashboard_view_model.dart';

class DashboardHeader extends StatelessWidget {
  const DashboardHeader({super.key, required this.vm});

  final DashboardViewModel vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vm.displayName,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                vm.modelName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            StatusChip(label: vm.vehicleStateLabel, type: vm.vehicleStateType),
            StatusChip(label: vm.connectivityLabel, type: vm.connectivityType),
          ],
        ),
      ],
    );
  }
}
