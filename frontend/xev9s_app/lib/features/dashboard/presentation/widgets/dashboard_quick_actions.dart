import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class DashboardQuickActions extends StatelessWidget {
  const DashboardQuickActions({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 450;

        final buttons = [
          _QuickActionButton(
            icon: Icons.location_on_outlined,
            label: 'Location',
            onPressed: () => context.go('/location'),
          ),
          _QuickActionButton(
            icon: Icons.bolt_rounded,
            label: 'Charging',
            onPressed: () => context.go('/charging'),
          ),
          _QuickActionButton(
            icon: Icons.tune_rounded,
            label: 'Remote Controls',
            onPressed: () => context.go('/controls'),
          ),
        ];

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buttons[0],
              const SizedBox(height: 8),
              buttons[1],
              const SizedBox(height: 8),
              buttons[2],
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: buttons[0]),
            const SizedBox(width: 12),
            Expanded(child: buttons[1]),
            const SizedBox(width: 12),
            Expanded(child: buttons[2]),
          ],
        );
      },
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: OutlinedButton.icon(
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: onPressed,
      ),
    );
  }
}
