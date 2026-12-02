import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../analytics/domain/analytics_summary.dart';
import 'report_enums.dart';

export 'report_enums.dart';
export 'report_filename_utils.dart';

/// Report metadata returned by `POST /reports`, `GET /reports`, and `GET /reports/{id}`.
class Report extends Equatable {
  const Report({
    required this.reportId,
    required this.vehicleId,
    required this.reportType,
    required this.format,
    required this.from,
    required this.to,
    required this.status,
    required this.requestedAt,
    this.completedAt,
    this.failureReason,
    this.downloadUrl,
  });

  final String reportId;
  final String vehicleId;
  final ReportType reportType;
  final ReportFormat format;
  final DateTime from;
  final DateTime to;
  final ReportStatus status;
  final DateTime requestedAt;
  final DateTime? completedAt;
  final String? failureReason;
  final String? downloadUrl;

  factory Report.fromJson(Map<String, dynamic> json) {
    final reportId = _requireNonEmptyString(
      json['report_id'] ?? json['reportId'],
      'report_id',
    );
    final vehicleId = _requireNonEmptyString(
      json['vehicle_id'] ?? json['vehicleId'],
      'vehicle_id',
    );
    final rawType = json['report_type'] ?? json['reportType'];
    if (rawType is! String || rawType.trim().isEmpty) {
      throw const FormatException('Missing or invalid report_type');
    }
    final rawFormat = json['format'];
    if (rawFormat is! String || rawFormat.trim().isEmpty) {
      throw const FormatException('Missing or invalid format');
    }
    final rawStatus = json['status'];
    if (rawStatus is! String || rawStatus.trim().isEmpty) {
      throw const FormatException('Missing or invalid status');
    }

    final from = _requireDate(json['from'], 'from');
    final to = _requireDate(json['to'], 'to');
    final requestedAt = _requireDate(
      json['requested_at'] ?? json['requestedAt'],
      'requested_at',
    );

    final rawCompleted = json['completed_at'] ?? json['completedAt'];
    final completedAt = rawCompleted is String && rawCompleted.trim().isNotEmpty
        ? DateTime.tryParse(rawCompleted.trim())
        : null;

    return Report(
      reportId: reportId,
      vehicleId: vehicleId,
      reportType: ReportType.fromApi(rawType),
      format: ReportFormat.fromApi(rawFormat),
      from: from,
      to: to,
      status: ReportStatus.fromApi(rawStatus),
      requestedAt: requestedAt,
      completedAt: completedAt,
      failureReason:
          (json['failure_reason'] ?? json['failureReason']) as String?,
      downloadUrl: (json['download_url'] ?? json['downloadUrl']) as String?,
    );
  }

  @override
  List<Object?> get props => [
    reportId,
    vehicleId,
    reportType,
    format,
    from,
    to,
    status,
    requestedAt,
    completedAt,
    failureReason,
    downloadUrl,
  ];
}

/// Request payload for `POST /reports`.
class CreateReportInput extends Equatable {
  const CreateReportInput({
    required this.vehicleId,
    required this.reportType,
    required this.format,
    required this.from,
    required this.to,
  });

  final String vehicleId;
  final ReportType reportType;
  final ReportFormat format;
  final DateTime from;
  final DateTime to;

  Map<String, dynamic> toJson() => {
    'vehicle_id': vehicleId,
    'report_type': reportType.toApi(),
    'format': format.toApi(),
    'from': formatLocalDateIso(from),
    'to': formatLocalDateIso(to),
  };

  @override
  List<Object?> get props => [vehicleId, reportType, format, from, to];
}

/// Downloaded binary report artifact.
class DownloadedFile extends Equatable {
  const DownloadedFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;

  @override
  List<Object?> get props => [bytes, fileName, mimeType];
}

String _requireNonEmptyString(Object? value, String fieldName) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing or invalid $fieldName');
  }
  return value.trim();
}

DateTime _requireDate(Object? value, String fieldName) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing or invalid $fieldName');
  }
  final parsed = DateTime.tryParse(value.trim());
  if (parsed == null) {
    throw FormatException('Invalid date format for $fieldName: $value');
  }
  return parsed;
}
