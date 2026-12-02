import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';

/// Presents [sheet] as a centered dialog on wide screens or a bottom sheet on
/// narrow screens.
Future<void> showTargetSliderModal(
  BuildContext context, {
  required Widget sheet,
}) {
  if (MediaQuery.of(context).size.width >= 720) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: sheet,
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
      child: sheet,
    ),
  );
}

/// Header row and subtitle for [TargetSliderSheet].
class TargetSliderHeader extends StatelessWidget {
  const TargetSliderHeader({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Set Charging Target',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            IconButton(icon: const Icon(Icons.close), onPressed: onClose),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Limit charge level to prolong battery longevity and health.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Error banner displayed inside [TargetSliderSheet] when saving fails.
class TargetServerErrorBanner extends StatelessWidget {
  const TargetServerErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('target_server_error'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Synchronized slider and numeric `%` input field for selecting the charging
/// target percentage.
class TargetSliderInputRow extends StatelessWidget {
  const TargetSliderInputRow({
    super.key,
    required this.selectedTarget,
    required this.textController,
    required this.isSaving,
    required this.onSliderChanged,
    required this.onTextChanged,
  });

  final int selectedTarget;
  final TextEditingController textController;
  final bool isSaving;
  final ValueChanged<double> onSliderChanged;
  final ValueChanged<String> onTextChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Slider(
            key: const Key('target_slider'),
            value: selectedTarget.toDouble().clamp(
              AppConstants.chargingTargetMin.toDouble(),
              AppConstants.chargingTargetMax.toDouble(),
            ),
            min: AppConstants.chargingTargetMin.toDouble(),
            max: AppConstants.chargingTargetMax.toDouble(),
            divisions:
                (AppConstants.chargingTargetMax -
                    AppConstants.chargingTargetMin) ~/
                AppConstants.chargingTargetStep,
            label: '$selectedTarget%',
            onChanged: isSaving ? null : onSliderChanged,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 72,
          child: TextField(
            key: const Key('target_input_field'),
            controller: textController,
            keyboardType: TextInputType.number,
            enabled: !isSaving,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              suffixText: '%',
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              border: OutlineInputBorder(),
            ),
            onChanged: onTextChanged,
          ),
        ),
      ],
    );
  }
}

/// Non-blocking warning shown when the current battery level is already above
/// the selected charging target.
class TargetAboveBatteryWarning extends StatelessWidget {
  const TargetAboveBatteryWarning({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.info_outline, size: 16, color: Colors.amber.shade800),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Battery is already above this target',
            style: TextStyle(color: Colors.amber.shade900, fontSize: 13),
          ),
        ),
      ],
    );
  }
}
