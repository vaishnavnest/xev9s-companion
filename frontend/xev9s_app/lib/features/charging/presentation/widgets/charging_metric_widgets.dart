import 'package:material_ui/material_ui.dart';

import 'charging_card_theme.dart';

class ChargingHeadlineMetric extends StatelessWidget {
  const ChargingHeadlineMetric({
    super.key,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.fontSize,
    this.letterSpacing,
    required this.palette,
    required this.alignment,
  });

  final String label;
  final String value;
  final Key valueKey;
  final double fontSize;
  final double? letterSpacing;
  final ChargingCardPalette palette;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: palette.secondaryText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          key: valueKey,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            color: palette.primaryText,
            letterSpacing: letterSpacing,
          ),
        ),
      ],
    );
  }
}

class ChargingFooterMetric extends StatelessWidget {
  const ChargingFooterMetric({
    super.key,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.palette,
  });

  final String label;
  final String value;
  final Key valueKey;
  final ChargingCardPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: palette.secondaryText,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          key: valueKey,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: palette.primaryText,
          ),
        ),
      ],
    );
  }
}

class ChargingScheduledBanner extends StatelessWidget {
  const ChargingScheduledBanner({
    super.key,
    required this.message,
    required this.palette,
  });

  final String message;
  final ChargingCardPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('scheduled_start_message'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.accentTeal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: palette.accentTeal.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 16,
            color: palette.accentTeal,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: palette.primaryText,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
