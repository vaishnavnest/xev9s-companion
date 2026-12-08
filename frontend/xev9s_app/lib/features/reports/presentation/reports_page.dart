import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_notification_banner.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/confirm_dialog.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../analytics/application/analytics_provider.dart';
import '../application/reports_provider.dart';
import '../domain/report.dart';
import 'widgets/report_request_sheet.dart';
import 'widgets/reports_list_body.dart';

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
    final analyticsPeriod = ref
        .read(analyticsProvider)
        .asData
        ?.value
        .summary
        ?.period;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialFrom =
        analyticsPeriod?.from ?? today.subtract(const Duration(days: 6));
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
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: 'New report requested',
        icon: Icons.description_outlined,
      );
    } else {
      final err = ref.read(reportRequestControllerProvider).error;
      final msg = err is AppError
          ? err.displayMessage
          : 'Failed to request report. Please try again.';
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: msg,
        icon: Icons.error_outline_rounded,
        accentColor: AppTheme.errorColor,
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
        showAppNotificationBanner(
          messenger: ScaffoldMessenger.of(context),
          title: 'Report ready',
          icon: Icons.file_download_done_rounded,
          actionLabel: 'Download',
          onAction: () {
            ref
                .read(reportDownloadControllerProvider.notifier)
                .download(completed.reportId, reportHint: completed);
          },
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
                    message: 'Generate a PDF or CSV report from your driving and energy history.',
                    actionLabel: 'Generate report',
                    onAction: _openRequestSheet,
                  ),
                ],
              ),
            );
          }

          return ReportsListBody(
            state: state,
            scrollController: _scrollController,
            onRefresh: () => ref.read(reportsProvider.notifier).refresh(),
            onLoadMore: () => ref.read(reportsProvider.notifier).loadMore(),
            onRetryReport: _retryFailedReport,
          );
        },
      ),
    );
  }
}
