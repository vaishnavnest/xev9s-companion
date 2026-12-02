import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/unit_formatter.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../reports/presentation/widgets/report_request_sheet.dart';
import '../../trips/application/trips_provider.dart';
import '../application/analytics_provider.dart';
import 'analytics_view_model.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_inline_error_banner.dart';
import 'widgets/analytics_summary_grid.dart';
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
    final initialStart =
        currentState.query.from ??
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
      setState(() => _customValidationError = validation);
      return;
    }

    setState(() => _customValidationError = null);
    await ref
        .read(analyticsProvider.notifier)
        .setCustomRange(picked.start, picked.end);
  }

  void _openReportSheet(AnalyticsState state) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from =
        state.summary?.period.from ??
        state.query.from ??
        today.subtract(const Duration(days: 6));
    final to = state.summary?.period.to ?? state.query.to ?? today;

    showReportRequestSheet(context, initialFrom: from, initialTo: to);
  }

  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(analyticsProvider);
    final formatter = ref.watch(unitFormatterProvider);

    return Scaffold(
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
                final trendChart = summary == null || summary.isEmpty
                    ? null
                    : AnalyticsTrendChart(
                        trend: summary.trend,
                        onViewSingleTrip: (tripId) =>
                            context.go('/trips/$tripId'),
                        onViewDayTrips: (range) {
                          ref.read(tripsProvider.notifier).setDateRange(range);
                          context.go('/trips');
                        },
                      );
                final summaryGrid = summary == null || summary.isEmpty
                    ? null
                    : AnalyticsSummaryGrid(
                        cards: AnalyticsViewModel.buildSummaryCards(
                          summary.metrics,
                          formatter: formatter,
                        ),
                        crossAxisCount: 2,
                      );

                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AnalyticsHeader(
                            state: state,
                            isWide: isWide,
                            onSelectPreset: (period) {
                              setState(() => _customValidationError = null);
                              ref
                                  .read(analyticsProvider.notifier)
                                  .setPreset(period);
                            },
                            onSelectCustom: () => _selectCustomRange(state),
                            onOpenReportSheet: () => _openReportSheet(state),
                          ),
                          if (_customValidationError != null) ...[
                            const SizedBox(height: 8),
                            AnalyticsInlineErrorBanner(
                              key: const Key('analytics_custom_range_error'),
                              message: _customValidationError!,
                            ),
                          ],
                          if (state.refreshError != null) ...[
                            const SizedBox(height: 8),
                            AnalyticsInlineErrorBanner(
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
                                message: 'Try selecting another period or custom date range to view driving and energy metrics.',
                              ),
                            )
                          else if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 5, child: summaryGrid!),
                                const SizedBox(width: 16),
                                Expanded(flex: 7, child: trendChart!),
                              ],
                            )
                          else ...[
                            summaryGrid!,
                            const SizedBox(height: 16),
                            trendChart!,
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
}
