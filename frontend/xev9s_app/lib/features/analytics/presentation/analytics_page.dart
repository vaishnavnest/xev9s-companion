import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../reports/presentation/widgets/report_request_sheet.dart';
import '../../trips/application/trips_provider.dart';
import '../application/analytics_provider.dart';
import '../domain/analytics_summary.dart';
import 'analytics_view_model.dart';
import 'widgets/analytics_trend_chart.dart';

/// Driving & Energy Analytics page (`/analytics`, UC-07).
class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  String? _customValidationError;

  Future<void> _selectCustomRange(AnalyticsState currentState) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialStart = currentState.query.from ??
        currentState.summary?.period.from ??
        today.subtract(const Duration(days: 6));
    final initialEnd =
        currentState.query.to ?? currentState.summary?.period.to ?? today;

    final safeStart = initialStart.isAfter(today) ? today : initialStart;
    final safeEnd = initialEnd.isAfter(today)
        ? today
        : (initialEnd.isBefore(safeStart) ? safeStart : initialEnd);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
      initialDateRange: DateTimeRange(start: safeStart, end: safeEnd),
    );
    if (picked == null || !mounted) return;

    final validation = Validators.dateRange(picked.start, picked.end);
    if (validation != null) {
      setState(() {
        _customValidationError = validation;
      });
      return;
    }

    setState(() {
      _customValidationError = null;
    });
    await ref
        .read(analyticsProvider.notifier)
        .setCustomRange(picked.start, picked.end);
  }

  void _openReportSheet(AnalyticsState state) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = state.summary?.period.from ??
        state.query.from ??
        today.subtract(const Duration(days: 6));
    final to = state.summary?.period.to ?? state.query.to ?? today;

    showReportRequestSheet(
      context,
      initialFrom: from,
      initialTo: to,
    );
  }

  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(analyticsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Driving & Energy'),
        actions: [
          TextButton.icon(
            key: const Key('analytics_reports_nav_btn'),
            onPressed: () => context.go('/analytics/reports'),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Reports'),
          ),
        ],
      ),
      body: AsyncValueView<AnalyticsState>(
        value: analyticsAsync,
        onRetry: () => ref.read(analyticsProvider.notifier).refresh(),
        data: (state) {
          final summary = state.summary;
          return RefreshIndicator(
            onRefresh: () => ref.read(analyticsProvider.notifier).refresh(),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 720;
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHeader(context, state, isWide),
                          if (_customValidationError != null) ...[
                            const SizedBox(height: 8),
                            _InlineErrorBanner(
                              key: const Key('analytics_custom_range_error'),
                              message: _customValidationError!,
                            ),
                          ],
                          if (state.refreshError != null) ...[
                            const SizedBox(height: 8),
                            _InlineErrorBanner(
                              key: const Key('analytics_refresh_error'),
                              message: state.refreshError is AppError
                                  ? (state.refreshError as AppError)
                                      .displayMessage
                                  : 'Unable to refresh analytics.',
                              onRetry: () => ref
                                  .read(analyticsProvider.notifier)
                                  .refresh(),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (summary == null || summary.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: EmptyState(
                                key: Key('analytics_empty_state'),
                                icon: Icons.ev_station_outlined,
                                title: 'No trips in this period',
                                message:
                                    'Try selecting another period or custom date range to view driving and energy metrics.',
                              ),
                            )
                          else if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: _SummaryGrid(
                                    cards: AnalyticsViewModel.buildSummaryCards(
                                      summary.metrics,
                                    ),
                                    crossAxisCount: 2,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  flex: 7,
                                  child: AnalyticsTrendChart(
                                    trend: summary.trend,
                                    onViewSingleTrip: (tripId) =>
                                        context.go('/trips/$tripId'),
                                    onViewDayTrips: (range) {
                                      ref
                                          .read(tripsProvider.notifier)
                                          .setDateRange(range);
                                      context.go('/trips');
                                    },
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            _SummaryGrid(
                              cards: AnalyticsViewModel.buildSummaryCards(
                                summary.metrics,
                              ),
                              crossAxisCount: 2,
                            ),
                            const SizedBox(height: 16),
                            AnalyticsTrendChart(
                              trend: summary.trend,
                              onViewSingleTrip: (tripId) =>
                                  context.go('/trips/$tripId'),
                              onViewDayTrips: (range) {
                                ref
                                    .read(tripsProvider.notifier)
                                    .setDateRange(range);
                                context.go('/trips');
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AnalyticsState state,
    bool isWide,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitle = state.summary != null
        ? AnalyticsViewModel.formatPeriodSubtitle(state.summary!.period)
        : null;

    final periodSelector = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _PeriodChip(
          key: const Key('analytics_period_day'),
          label: 'Day',
          selected: state.query.period == AnalyticsPeriodType.day,
          onSelected: () {
            setState(() => _customValidationError = null);
            ref
                .read(analyticsProvider.notifier)
                .setPreset(AnalyticsPeriodType.day);
          },
        ),
        _PeriodChip(
          key: const Key('analytics_period_week'),
          label: 'Week',
          selected: state.query.period == AnalyticsPeriodType.week,
          onSelected: () {
            setState(() => _customValidationError = null);
            ref
                .read(analyticsProvider.notifier)
                .setPreset(AnalyticsPeriodType.week);
          },
        ),
        _PeriodChip(
          key: const Key('analytics_period_month'),
          label: 'Month',
          selected: state.query.period == AnalyticsPeriodType.month,
          onSelected: () {
            setState(() => _customValidationError = null);
            ref
                .read(analyticsProvider.notifier)
                .setPreset(AnalyticsPeriodType.month);
          },
        ),
        _PeriodChip(
          key: const Key('analytics_period_custom'),
          label: 'Custom...',
          selected: state.query.period == AnalyticsPeriodType.custom,
          onSelected: () => _selectCustomRange(state),
        ),
      ],
    );

    final generateButton = FilledButton.icon(
      key: const Key('analytics_generate_report_btn'),
      onPressed: () => _openReportSheet(state),
      style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
      icon: const Icon(Icons.file_download_outlined),
      label: const Text('Generate report'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isWide)
          Row(
            children: [
              Expanded(child: periodSelector),
              const SizedBox(width: 12),
              generateButton,
            ],
          )
        else ...[
          periodSelector,
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: generateButton),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle,
            key: const Key('analytics_period_subtitle'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({
    required this.cards,
    required this.crossAxisCount,
  });

  final List<AnalyticsCardItem> cards;
  final int crossAxisCount;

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
        return Semantics(
          label: '${item.title}: ${item.valueText}',
          child: Card(
            key: Key('analytics_card_${item.id}'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    item.valueText,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
