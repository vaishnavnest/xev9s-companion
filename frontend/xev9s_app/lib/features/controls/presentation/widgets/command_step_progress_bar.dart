import 'package:material_ui/material_ui.dart';

class CommandStepProgressBar extends StatelessWidget {
  const CommandStepProgressBar({
    super.key,
    required this.currentStep,
    this.isFinal = false,
    this.isError = false,
  });

  final int currentStep;
  final bool isFinal;
  final bool isError;

  static const List<String> _steps = [
    'Submitted',
    'Accepted',
    'Executing',
    'Result',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = isError
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    final onActiveColor = isError
        ? theme.colorScheme.onError
        : theme.colorScheme.onPrimary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _steps.length; i++)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: i == 0
                          ? const SizedBox.shrink()
                          : Container(
                              height: 2,
                              color: i <= currentStep
                                  ? activeColor
                                  : theme.colorScheme.outlineVariant,
                            ),
                    ),
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: i <= currentStep
                          ? activeColor
                          : theme.colorScheme.surfaceContainerHighest,
                      child: (i < currentStep || (isFinal && i == currentStep))
                          ? Icon(
                              isError && i == currentStep
                                  ? Icons.close
                                  : Icons.check,
                              size: 14,
                              color: onActiveColor,
                            )
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: i == currentStep
                                    ? onActiveColor
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                    ),
                    Expanded(
                      child: i == _steps.length - 1
                          ? const SizedBox.shrink()
                          : Container(
                              height: 2,
                              color: i < currentStep
                                  ? activeColor
                                  : theme.colorScheme.outlineVariant,
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _steps[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i == currentStep
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: i <= currentStep
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
