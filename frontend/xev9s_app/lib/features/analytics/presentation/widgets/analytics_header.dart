import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/analytics_provider.dart';
import '../../domain/analytics_summary.dart';
import '../analytics_view_model.dart';
import 'analytics_period_chip.dart';

class AnalyticsHeader extends StatelessWidget {
  const AnalyticsHeader({
    super.key,
    required this.state,
    required this.isWide,
    required this.onSelectPreset,
    required this.onSelectCustom,
    required this.onOpenReportSheet,
  });

  final AnalyticsState state;
  final bool isWide;
  final ValueChanged<AnalyticsPeriodType> onSelectPreset;
  final VoidCallback onSelectCustom;
  final VoidCallback onOpenReportSheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitle = state.summary != null
        ? AnalyticsViewModel.formatPeriodSubtitle(state.summary!.period)
        : null;

    final periodSelector = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: AnalyticsPeriodChip(
              key: const Key('analytics_period_day'),
              label: 'Day',
              selected: state.query.period == AnalyticsPeriodType.day,
              onSelected: () => onSelectPreset(AnalyticsPeriodType.day),
            ),
          ),
          Expanded(
            child: AnalyticsPeriodChip(
              key: const Key('analytics_period_week'),
              label: 'Week',
              selected: state.query.period == AnalyticsPeriodType.week,
              onSelected: () => onSelectPreset(AnalyticsPeriodType.week),
            ),
          ),
          Expanded(
            child: AnalyticsPeriodChip(
              key: const Key('analytics_period_month'),
              label: 'Month',
              selected: state.query.period == AnalyticsPeriodType.month,
              onSelected: () => onSelectPreset(AnalyticsPeriodType.month),
            ),
          ),
          Expanded(
            child: AnalyticsPeriodChip(
              key: const Key('analytics_period_custom'),
              label: 'Custom...',
              selected: state.query.period == AnalyticsPeriodType.custom,
              onSelected: onSelectCustom,
            ),
          ),
        ],
      ),
    );

    final reportsButton = OutlinedButton.icon(
      key: const Key('analytics_reports_nav_btn'),
      onPressed: () => context.go('/analytics/reports'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(120, 48),
        backgroundColor: colors.surface,
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.primary.withValues(alpha: 0.45)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      icon: const Icon(Icons.description_outlined, size: 18),
      label: const Text('Reports'),
    );

    final generateButton = FilledButton.icon(
      key: const Key('analytics_generate_report_btn'),
      onPressed: onOpenReportSheet,
      style: FilledButton.styleFrom(
        minimumSize: const Size(160, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      icon: const Icon(Icons.file_download_outlined, size: 18),
      label: const Text('Generate report'),
    );

    final dayCount = state.summary != null
        ? state.summary!.period.to
                  .difference(state.summary!.period.from)
                  .inDays +
              1
        : null;
    final dayCountLabel = dayCount != null
        ? (dayCount == 1 ? '1 Day' : '$dayCount Days')
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isWide)
          Row(
            children: [
              Expanded(child: periodSelector),
              const SizedBox(width: 12),
              generateButton,
              const SizedBox(width: 8),
              reportsButton,
            ],
          )
        else ...[
          periodSelector,
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: generateButton),
              const SizedBox(width: 10),
              Expanded(child: reportsButton),
            ],
          ),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                subtitle,
                key: const Key('analytics_period_subtitle'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
              ),
              const Spacer(),
              if (dayCountLabel != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    dayCountLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
