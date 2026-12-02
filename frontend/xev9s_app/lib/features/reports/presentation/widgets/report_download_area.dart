import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/reports_provider.dart';
import '../../domain/report.dart';

/// Banner shown at the top of the reports list when status polling times out.
class ReportPollingTimeoutBanner extends StatelessWidget {
  const ReportPollingTimeoutBanner({super.key, required this.onRefresh});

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
            TextButton(onPressed: onRefresh, child: const Text('Refresh')),
          ],
        ),
      ),
    );
  }
}

/// Download button, saved file confirmation, and error display for a completed
/// [Report].
class ReportDownloadArea extends ConsumerWidget {
  const ReportDownloadArea({
    super.key,
    required this.report,
    required this.downloadState,
  });

  final Report report;
  final ReportDownloadState downloadState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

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
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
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
}
