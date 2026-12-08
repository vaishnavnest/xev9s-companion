import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/reports/domain/report.dart';

void main() {
  group('Report.fromJson', () {
    test('parses all fields and statuses', () {
      for (final statusStr in ['requested', 'processing', 'completed', 'failed']) {
        final report = Report.fromJson({
          'report_id': 'rpt_1',
          'vehicle_id': 'veh_1',
          'report_type': 'trip',
          'format': 'pdf',
          'from': '2026-11-10',
          'to': '2026-11-16',
          'status': statusStr,
          'requested_at': '2026-11-16T10:00:00Z',
          'completed_at':
              statusStr == 'completed' ? '2026-11-16T10:00:08Z' : null,
          'failure_reason':
              statusStr == 'failed' ? 'No data available' : null,
          'download_url':
              statusStr == 'completed' ? '/reports/rpt_1/download' : null,
        });
        expect(report.status, ReportStatus.fromApi(statusStr));
        expect(
          report.status.isFinal,
          statusStr == 'completed' || statusStr == 'failed',
        );
      }
    });

    test('maps unknown enums safely and throws on missing required fields', () {
      final report = Report.fromJson({
        'report_id': 'rpt_2',
        'vehicle_id': 'veh_1',
        'report_type': 'CUSTOM_UNKNOWN',
        'format': 'XLSX',
        'from': '2026-11-10',
        'to': '2026-11-16',
        'status': 'QUEUED',
        'requested_at': '2026-11-16T10:00:00Z',
      });
      expect(report.reportType, ReportType.unknown);
      expect(report.format, ReportFormat.unknown);
      expect(report.status, ReportStatus.unknown);

      expect(
        () => Report.fromJson({'vehicle_id': 'veh_1'}),
        throwsFormatException,
      );
    });
  });

  group('File name builder & Content-Disposition', () {
    test('extracts quoted and UTF-8 filenames and strips unsafe chars', () {
      expect(
        resolveReportFileName(
          contentDisposition: 'attachment; filename="My Report (1).pdf"',
        ),
        'my_report_1.pdf',
      );
      expect(
        resolveReportFileName(
          contentDisposition:
              "attachment; filename*=UTF-8''xev9s%20energy%20report.csv",
        ),
        'xev9s_energy_report.csv',
      );
      expect(
        resolveReportFileName(
          contentDisposition: 'attachment; filename="../../etc/passwd.pdf"',
        ),
        'passwd.pdf',
      );
    });

    test('falls back to xev9s_<type>_<from>_<to>.<ext> when header absent', () {
      final report = Report(
        reportId: 'rpt_1',
        vehicleId: 'veh_1',
        reportType: ReportType.energy,
        format: ReportFormat.csv,
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 16),
        status: ReportStatus.completed,
        requestedAt: DateTime(2026, 11, 16, 10),
      );
      expect(
        resolveReportFileName(contentDisposition: null, report: report),
        'xev9s_energy_2026-11-10_2026-11-16.csv',
      );
    });
  });
}
