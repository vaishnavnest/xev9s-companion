import 'dart:typed_data';
import 'package:equatable/equatable.dart';
import '../../analytics/domain/analytics_summary.dart';

/// Supported report categories.
enum ReportType {
  trip,
  energy,
  unknown;

  String toApi() => name;

  String get label => switch (this) {
        ReportType.trip => 'Trip',
        ReportType.energy => 'Energy',
        ReportType.unknown => 'Unknown',
      };

  static ReportType fromApi(Object? value) {
    if (value is! String) return ReportType.unknown;
    switch (value.trim().toLowerCase()) {
      case 'trip':
        return ReportType.trip;
      case 'energy':
        return ReportType.energy;
      default:
        return ReportType.unknown;
    }
  }
}

/// Supported export formats.
enum ReportFormat {
  pdf,
  csv,
  unknown;

  String toApi() => name;

  String get label => switch (this) {
        ReportFormat.pdf => 'PDF',
        ReportFormat.csv => 'CSV',
        ReportFormat.unknown => 'Unknown',
      };

  String get extension => switch (this) {
        ReportFormat.pdf => 'pdf',
        ReportFormat.csv => 'csv',
        ReportFormat.unknown => 'bin',
      };

  String get expectedMimeType => switch (this) {
        ReportFormat.pdf => 'application/pdf',
        ReportFormat.csv => 'text/csv',
        ReportFormat.unknown => 'application/octet-stream',
      };

  static ReportFormat fromApi(Object? value) {
    if (value is! String) return ReportFormat.unknown;
    switch (value.trim().toLowerCase()) {
      case 'pdf':
        return ReportFormat.pdf;
      case 'csv':
        return ReportFormat.csv;
      default:
        return ReportFormat.unknown;
    }
  }
}

/// Asynchronous report lifecycle status.
enum ReportStatus {
  requested,
  processing,
  completed,
  failed,
  unknown;

  String toApi() => name;

  bool get isFinal =>
      this == ReportStatus.completed || this == ReportStatus.failed;

  String get label => switch (this) {
        ReportStatus.requested => 'Requested',
        ReportStatus.processing => 'Processing',
        ReportStatus.completed => 'Completed',
        ReportStatus.failed => 'Failed',
        ReportStatus.unknown => 'Unknown',
      };

  static ReportStatus fromApi(Object? value) {
    if (value is! String) return ReportStatus.unknown;
    switch (value.trim().toLowerCase()) {
      case 'requested':
        return ReportStatus.requested;
      case 'processing':
        return ReportStatus.processing;
      case 'completed':
        return ReportStatus.completed;
      case 'failed':
        return ReportStatus.failed;
      default:
        return ReportStatus.unknown;
    }
  }
}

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
    final completedAt =
        rawCompleted is String && rawCompleted.trim().isNotEmpty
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
      failureReason: (json['failure_reason'] ?? json['failureReason']) as String?,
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

/// Resolves a safe download filename from an optional `Content-Disposition`
/// header, falling back to `xev9s_<type>_<from>_<to>.<ext>`.
String resolveReportFileName({
  String? contentDisposition,
  Report? report,
  String? fallbackReportId,
  ReportFormat fallbackFormat = ReportFormat.pdf,
}) {
  final extracted = extractFileNameFromContentDisposition(contentDisposition);
  if (extracted != null && extracted.isNotEmpty) {
    return sanitizeFileName(extracted);
  }
  if (report != null) {
    final type = report.reportType.toApi().toLowerCase();
    final from = formatLocalDateIso(report.from);
    final to = formatLocalDateIso(report.to);
    final ext = report.format.extension;
    return sanitizeFileName('xev9s_${type}_${from}_$to.$ext');
  }
  final id = (fallbackReportId ?? 'report').toLowerCase();
  return sanitizeFileName('xev9s_report_$id.${fallbackFormat.extension}');
}

/// Parses `filename*` (RFC 5987 UTF-8) or `filename` from `Content-Disposition`.
String? extractFileNameFromContentDisposition(String? header) {
  if (header == null || header.trim().isEmpty) return null;

  // Prefer RFC 5987 filename*=UTF-8''...
  final utf8Match = RegExp(
    r"filename\*\s*=\s*(?:UTF-8|utf-8)''([^;\r\n]+)",
  ).firstMatch(header);
  if (utf8Match != null) {
    final raw = utf8Match.group(1)?.trim();
    if (raw != null && raw.isNotEmpty) {
      try {
        return Uri.decodeFull(raw);
      } catch (_) {
        return raw;
      }
    }
  }

  // Fallback to quoted or unquoted filename=...
  final quotedMatch = RegExp(
    r'filename\s*=\s*"([^"\r\n]+)"',
    caseSensitive: false,
  ).firstMatch(header);
  if (quotedMatch != null) {
    final raw = quotedMatch.group(1)?.trim();
    if (raw != null && raw.isNotEmpty) return raw;
  }

  final unquotedMatch = RegExp(
    r'filename\s*=\s*([^;\r\n]+)',
    caseSensitive: false,
  ).firstMatch(header);
  if (unquotedMatch != null) {
    final raw = unquotedMatch.group(1)?.trim();
    if (raw != null && raw.isNotEmpty) return raw;
  }

  return null;
}

/// Strips directory paths and unsafe characters, returning a lowercase safe name.
String sanitizeFileName(String raw) {
  final base = raw.split(RegExp(r'[/\\]')).last.trim().toLowerCase();
  final cleaned = base
      .replaceAll(RegExp(r'\s+'), '_')
      .replaceAll(RegExp(r'[^a-z0-9._-]'), '');
  final collapsed = cleaned.replaceAll(RegExp(r'\.{2,}'), '.');
  if (collapsed.isEmpty || collapsed == '.') {
    return 'xev9s_report.bin';
  }
  return collapsed;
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
