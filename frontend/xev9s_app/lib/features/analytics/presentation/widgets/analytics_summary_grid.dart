import 'package:material_ui/material_ui.dart';

import '../analytics_view_model.dart';

class AnalyticsSummaryGrid extends StatelessWidget {
  const AnalyticsSummaryGrid({
    super.key,
    required this.cards,
    required this.crossAxisCount,
  });

  final List<AnalyticsCardItem> cards;
  final int crossAxisCount;

  static IconData _iconForCard(String id) => switch (id) {
    'total_distance' => Icons.trending_up_rounded,
    'trip_count' => Icons.map_outlined,
    'driving_time' => Icons.schedule,
    'average_speed' => Icons.speed_rounded,
    'energy_used' => Icons.bolt_rounded,
    'efficiency' => Icons.bar_chart_rounded,
    _ => Icons.analytics_outlined,
  };

  static (String primary, String unit) _splitValueAndUnit(String valueText) {
    final parts = valueText.split(' ');
    if (parts.length == 2 &&
        valueText != AnalyticsViewModel.unavailableLabel &&
        !valueText.contains('h ')) {
      return (parts[0], ' ${parts[1]}');
    }
    if (parts.length == 3 && parts[1] == 'kWh/100') {
      return (parts[0], ' ${parts[1]} ${parts[2]}');
    }
    return (valueText, '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return GridView.builder(
      key: const Key('analytics_summary_grid'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.55,
      ),
      itemCount: cards.length,
      itemBuilder: (context, index) {
        final item = cards[index];
        final (primary, unit) = _splitValueAndUnit(item.valueText);
        final isUnavailable =
            item.valueText == AnalyticsViewModel.unavailableLabel;
        return Semantics(
          label: '${item.title}: ${item.valueText}',
          child: Container(
            key: Key('analytics_card_${item.id}'),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _iconForCard(item.id),
                        size: 15,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: primary,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isUnavailable
                              ? colors.onSurfaceVariant
                              : colors.onSurface,
                        ),
                      ),
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: unit,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
