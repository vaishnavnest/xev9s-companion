import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/status_chip.dart';
import '../../application/reports_provider.dart';
import '../../domain/report.dart';
import '../reports_view_model.dart';
import 'report_download_area.dart';

/// Card displaying a single [Report] item with status, timestamps, and
/// download or retry actions.
class ReportCard extends ConsumerWidget {
  const ReportCard({
    super.key,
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
              ReportDownloadArea(report: report, downloadState: downloadState),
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
