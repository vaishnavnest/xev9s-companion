import '../../analytics/domain/analytics_summary.dart';
import 'report.dart';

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

  final utf8Match = RegExp(r"filename\*\s*=\s*(?:UTF-8|utf-8)''([^;\r\n]+)")
      .firstMatch(header);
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
