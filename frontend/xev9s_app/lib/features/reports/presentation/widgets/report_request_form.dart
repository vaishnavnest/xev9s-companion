import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/report.dart';

/// Form controls and submit action rendered inside [ReportRequestSheet].
class ReportRequestFormFields extends StatelessWidget {
  const ReportRequestFormFields({
    super.key,
    required this.reportType,
    required this.format,
    required this.from,
    required this.to,
    required this.dateValidationError,
    required this.submitErrorText,
    required this.isSubmitting,
    required this.isValid,
    required this.onReportTypeChanged,
    required this.onFormatChanged,
    required this.onPickDateRange,
    required this.onClose,
    required this.onSubmit,
  });

  final ReportType reportType;
  final ReportFormat format;
  final DateTime from;
  final DateTime to;
  final String? dateValidationError;
  final String? submitErrorText;
  final bool isSubmitting;
  final bool isValid;
  final ValueChanged<ReportType> onReportTypeChanged;
  final ValueChanged<ReportFormat> onFormatChanged;
  final VoidCallback onPickDateRange;
  final VoidCallback onClose;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat('d MMM yyyy');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Generate report', style: theme.textTheme.titleLarge),
            ),
            IconButton(
              key: const Key('report_sheet_close_btn'),
              onPressed: isSubmitting ? null : onClose,
              icon: const Icon(Icons.close),
              tooltip: 'Close',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Report type', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<ReportType>(
          key: const Key('report_type_selector'),
          segments: const [
            ButtonSegment(value: ReportType.trip, label: Text('Trip')),
            ButtonSegment(value: ReportType.energy, label: Text('Energy')),
          ],
          selected: {reportType},
          onSelectionChanged: isSubmitting
              ? null
              : (sel) => onReportTypeChanged(sel.first),
        ),
        const SizedBox(height: 16),
        Text('Format', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<ReportFormat>(
          key: const Key('report_format_selector'),
          segments: const [
            ButtonSegment(value: ReportFormat.pdf, label: Text('PDF')),
            ButtonSegment(value: ReportFormat.csv, label: Text('CSV')),
          ],
          selected: {format},
          onSelectionChanged: isSubmitting
              ? null
              : (sel) => onFormatChanged(sel.first),
        ),
        const SizedBox(height: 16),
        Text('Date range', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('report_date_range_btn'),
          onPressed: isSubmitting ? null : onPickDateRange,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            alignment: Alignment.centerLeft,
          ),
          icon: const Icon(Icons.date_range),
          label: Text('${dateFmt.format(from)} - ${dateFmt.format(to)}'),
        ),
        if (dateValidationError != null) ...[
          const SizedBox(height: 6),
          Text(
            dateValidationError!,
            key: const Key('report_date_validation_error'),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
        ],
        if (submitErrorText != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('report_submit_error'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              submitErrorText!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Reports use kilometres.',
          key: const Key('report_units_note'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('report_submit_btn'),
          onPressed: (!isValid || isSubmitting) ? null : onSubmit,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Request report'),
        ),
      ],
    );
  }
}
