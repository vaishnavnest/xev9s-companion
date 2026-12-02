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
