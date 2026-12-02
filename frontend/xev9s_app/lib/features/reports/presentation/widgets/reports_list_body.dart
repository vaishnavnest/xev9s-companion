import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_exception.dart';
import '../../application/reports_provider.dart';
import '../../domain/report.dart';
import 'report_card.dart';
import 'report_download_area.dart';

/// Pull-to-refresh, paginated list body for [ReportsPage] with polling timeout
/// banner and inline retry support.
class ReportsListBody extends StatelessWidget {
  const ReportsListBody({
    super.key,
    required this.state,
    required this.scrollController,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onRetryReport,
  });

  final ReportsState state;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;
  final ValueChanged<Report> onRetryReport;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView.builder(
            key: const Key('reports_list_view'),
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount:
                state.items.length +
                (state.pollingTimedOut ? 1 : 0) +
                (state.isLoadingMore || state.error != null ? 1 : 0),
            itemBuilder: (context, index) {
              var cursor = index;
              if (state.pollingTimedOut) {
                if (cursor == 0) {
                  return ReportPollingTimeoutBanner(onRefresh: onRefresh);
                }
                cursor--;
              }

              if (cursor < state.items.length) {
                final report = state.items[cursor];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ReportCard(
                    report: report,
                    onRetryReport: () => onRetryReport(report),
                  ),
                );
              }

              if (state.isLoadingMore) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              final errMsg = state.error is AppError
                  ? (state.error as AppError).displayMessage
                  : 'Failed to load more reports.';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: Text(errMsg)),
                    const SizedBox(width: 12),
                    TextButton(
                      key: const Key('reports_inline_retry_btn'),
                      onPressed: state.items.isEmpty ? onRefresh : onLoadMore,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
