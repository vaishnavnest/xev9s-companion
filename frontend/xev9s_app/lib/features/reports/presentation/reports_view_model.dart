import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/formatters.dart';
import '../domain/report.dart';

/// Pure Dart view-model for a single [Report] list item.
class ReportItemViewModel extends Equatable {
  const ReportItemViewModel({
    required this.report,
    required this.title,
    required this.dateRangeText,
    required this.requestedAtText,
    required this.completedAtText,
    required this.statusLabel,
    this.failureReasonText,
  });

  final Report report;
  final String title;
  final String dateRangeText;
  final String requestedAtText;
  final String completedAtText;
  final String statusLabel;
  final String? failureReasonText;

  factory ReportItemViewModel.fromReport(Report report) {
    final fromLocal = report.from.isUtc ? report.from.toLocal() : report.from;
    final toLocal = report.to.isUtc ? report.to.toLocal() : report.to;
    final dateFmt = DateFormat('d MMM yyyy');

    return ReportItemViewModel(
      report: report,
      title: '${report.reportType.label} Report (${report.format.label})',
      dateRangeText: '${dateFmt.format(fromLocal)} - ${dateFmt.format(toLocal)}',
      requestedAtText: Formatters.formatDateTime(report.requestedAt),
      completedAtText: Formatters.formatDateTime(report.completedAt),
      statusLabel: report.status.label,
      failureReasonText: report.status == ReportStatus.failed
          ? (report.failureReason?.trim().isNotEmpty == true
              ? report.failureReason!.trim()
              : 'Report generation failed.')
          : null,
    );
  }

  @override
  List<Object?> get props => [
        report,
        title,
        dateRangeText,
        requestedAtText,
        completedAtText,
        statusLabel,
        failureReasonText,
      ];
}
