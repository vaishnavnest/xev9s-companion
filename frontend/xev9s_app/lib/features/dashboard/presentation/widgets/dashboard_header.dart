import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../../../vehicles/presentation/vehicle_switcher_sheet.dart';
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
          child: Semantics(
            button: true,
            label: 'Switch vehicle, current ${vm.displayName}',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showVehicleSwitcher(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            vm.displayName,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vm.vehicleIdDisplay,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
