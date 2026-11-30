import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/confirm_dialog.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../analytics/application/analytics_provider.dart';
import '../application/reports_provider.dart';
import '../domain/report.dart';
import 'reports_view_model.dart';
import 'widgets/report_request_sheet.dart';

/// Paginated list of requested driving & energy reports (`/analytics/reports`).
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  final ScrollController _scrollController = ScrollController();
  ReportsNotifier? _reportsNotifier;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _reportsNotifier = ref.read(reportsProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reportsNotifier?.setScreenVisible(true);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _reportsNotifier?.setScreenVisible(false);
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      ref.read(reportsProvider.notifier).loadMore();
    }
  }

  void _openRequestSheet() {
    final analyticsPeriod =
        ref.read(analyticsProvider).asData?.value.summary?.period;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialFrom = analyticsPeriod?.from ??
        today.subtract(const Duration(days: 6));
    final initialTo = analyticsPeriod?.to ?? today;

    showReportRequestSheet(
      context,
      initialFrom: initialFrom,
      initialTo: initialTo,
    );
  }

  Future<void> _retryFailedReport(Report report) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Request report again?',
      content:
          'This will submit a new ${report.reportType.label} (${report.format.label}) report request with the same date range.',
      confirmLabel: 'Request again',
    );
    if (!confirmed || !mounted) return;

    final created = await ref
        .read(reportRequestControllerProvider.notifier)
        .retryFailedReport(report);
    if (!mounted) return;
    if (created != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New report requested')),
      );
    } else {
      final err = ref.read(reportRequestControllerProvider).error;
      final msg = err is AppError
          ? err.displayMessage
          : 'Failed to request report. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(reportsProvider);

    ref.listen<AsyncValue<ReportsState>>(reportsProvider, (prev, next) {
      final completed = next.asData?.value.recentlyCompletedReport;
      if (completed != null &&
          completed != prev?.asData?.value.recentlyCompletedReport) {
        ref.read(reportsProvider.notifier).clearRecentlyCompletedReport();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Report ready'),
            action: SnackBarAction(
              label: 'Download',
              onPressed: () {
                ref
                    .read(reportDownloadControllerProvider.notifier)
                    .download(completed.reportId, reportHint: completed);
              },
            ),
          ),
        );
      }
    });

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        backgroundColor: theme.scaffoldBackgroundColor,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            color: colors.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        actions: [
          IconButton(
            key: const Key('reports_generate_action_btn'),
            onPressed: _openRequestSheet,
            icon: const Icon(Icons.add_chart),
            tooltip: 'Generate report',
          ),
        ],
      ),
      body: AsyncValueView<ReportsState>(
        value: reportsAsync,
        onRetry: () => ref.read(reportsProvider.notifier).loadFirstPage(),
        data: (state) {
          if (state.items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.read(reportsProvider.notifier).refresh(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 64),
                  EmptyState(
                    icon: Icons.description_outlined,
                    title: 'No reports yet',
                    message:
                        'Generate a PDF or CSV report from your driving and energy history.',
                    actionLabel: 'Generate report',
                    onAction: _openRequestSheet,
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(reportsProvider.notifier).refresh(),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: ListView.builder(
                  key: const Key('reports_list_view'),
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length +
                      (state.pollingTimedOut ? 1 : 0) +
                      (state.isLoadingMore || state.error != null ? 1 : 0),
                  itemBuilder: (context, index) {
                    var cursor = index;
                    if (state.pollingTimedOut) {
                      if (cursor == 0) {
                        return _PollingTimeoutBanner(
                          onRefresh: () =>
                              ref.read(reportsProvider.notifier).refresh(),
                        );
                      }
                      cursor--;
                    }

                    if (cursor < state.items.length) {
                      final report = state.items[cursor];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ReportCard(
                          report: report,
                          onRetryReport: () => _retryFailedReport(report),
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
                            onPressed: () {
                              if (state.items.isEmpty) {
                                ref.read(reportsProvider.notifier).refresh();
                              } else {
                                ref.read(reportsProvider.notifier).loadMore();
                              }
                            },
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
        },
      ),
    );
  }
}

class _PollingTimeoutBanner extends StatelessWidget {
  const _PollingTimeoutBanner({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: const Key('reports_polling_timeout_banner'),
      color: colors.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.hourglass_bottom, color: colors.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Still processing. Check back later.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
            TextButton(
              onPressed: onRefresh,
              child: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({
    required this.report,
    required this.onRetryReport,
  });

  final Report report;
  final VoidCallback onRetryReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final vm = ReportItemViewModel.fromReport(report);
    final downloadMap = ref.watch(reportDownloadControllerProvider);
    final downloadState =
        downloadMap[report.reportId] ?? const ReportDownloadState.idle();

    return Card(
      key: Key('report_card_${report.reportId}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vm.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        vm.dateRangeText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusChip(report.status),
              ],
            ),
            if (!report.status.isFinal) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(
                key: Key('report_pending_progress'),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(
                  'Requested: ${vm.requestedAtText}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Completed: ${vm.completedAtText}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (vm.failureReasonText != null) ...[
              const SizedBox(height: 8),
              Text(
                vm.failureReasonText!,
                key: Key('report_failure_reason_${report.reportId}'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
            if (report.status == ReportStatus.completed) ...[
              const SizedBox(height: 12),
              _buildDownloadArea(context, ref, downloadState, theme, colors),
            ] else if (report.status == ReportStatus.failed) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: Key('report_retry_btn_${report.reportId}'),
                onPressed: onRetryReport,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(140, 48),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Request again'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadArea(
    BuildContext context,
    WidgetRef ref,
    ReportDownloadState downloadState,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              key: Key('report_download_btn_${report.reportId}'),
              onPressed: downloadState.isDownloading
                  ? null
                  : () => ref
                      .read(reportDownloadControllerProvider.notifier)
                      .download(report.reportId, reportHint: report),
              style: FilledButton.styleFrom(
                minimumSize: const Size(140, 48),
              ),
              icon: downloadState.isDownloading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download),
              label: Text(
                downloadState.isDownloading
                    ? 'Downloading...'
                    : (downloadState.phase == ReportDownloadPhase.failed
                        ? 'Retry'
                        : 'Download'),
              ),
            ),
            if (downloadState.phase == ReportDownloadPhase.saved &&
                downloadState.fileName != null)
              Text(
                downloadState.savedLocation != null &&
                        downloadState.savedLocation!.isNotEmpty
                    ? 'Saved ${downloadState.fileName} (${downloadState.savedLocation})'
                    : 'Saved ${downloadState.fileName}',
                key: Key('report_saved_text_${report.reportId}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.primary,
                ),
              ),
          ],
        ),
        if (downloadState.phase == ReportDownloadPhase.failed &&
            downloadState.errorMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            downloadState.errorMessage!,
            key: Key('report_download_error_${report.reportId}'),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
        ],
      ],
    );
  }

  StatusChip _buildStatusChip(ReportStatus status) {
    return switch (status) {
      ReportStatus.requested => StatusChip(
          label: status.label,
          icon: Icons.schedule,
          type: ChipStatusType.info,
        ),
      ReportStatus.processing => StatusChip(
          label: status.label,
          icon: Icons.sync,
          type: ChipStatusType.warning,
        ),
      ReportStatus.completed => StatusChip(
          label: status.label,
          icon: Icons.check_circle_outline,
          type: ChipStatusType.success,
        ),
      ReportStatus.failed => StatusChip(
          label: status.label,
          icon: Icons.error_outline,
          type: ChipStatusType.error,
        ),
      ReportStatus.unknown => StatusChip(
          label: status.label,
          icon: Icons.help_outline,
          type: ChipStatusType.info,
        ),
    };
  }
}
