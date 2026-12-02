import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers.dart';
import '../domain/report.dart';

/// Abstract contract for report generation, status polling, and downloads.
abstract class ReportRepository {
  Future<Report> requestReport(CreateReportInput input);

  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  });

  Future<Report> getReport(String reportId);

  Future<DownloadedFile> download(String reportId, {Report? reportHint});
}

/// Production implementation of [ReportRepository] backed by [ApiClient].
class ApiReportRepository implements ReportRepository {
  ApiReportRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<Report> requestReport(CreateReportInput input) {
    return apiClient.post<Report>(
      '/reports',
      body: input.toJson(),
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON object for Report');
        }
        return Report.fromJson(json);
      },
    );
  }

  @override
  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  }) {
    final query = <String, dynamic>{
      'page': page ?? 1,
      'page_size': pageSize ?? AppConstants.reportsPageSize,
      'sort': sort ?? '-requested_at',
      if (vehicleId != null && vehicleId.isNotEmpty) 'vehicle_id': vehicleId,
      if (status != null && status != ReportStatus.unknown)
        'status': status.toApi(),
    };

    return apiClient.get<PagedResult<Report>>(
      '/reports',
      query: query,
      parse: (json) {
        if (json is List) {
          final items = json
              .whereType<Map<String, dynamic>>()
              .map(Report.fromJson)
              .toList();
          return PagedResult<Report>(items: items);
        }
        if (json is Map<String, dynamic>) {
          final rawList = json['reports'] ?? json['items'];
          if (rawList is! List) {
            throw const FormatException('Missing reports list in response');
          }
          final items = rawList
              .whereType<Map<String, dynamic>>()
              .map(Report.fromJson)
              .toList();
          final rawPagination = json['pagination'];
          final pagination = rawPagination is Map<String, dynamic>
              ? Pagination(
                  page: (rawPagination['page'] as num?)?.toInt() ?? (page ?? 1),
                  pageSize:
                      ((rawPagination['page_size'] ?? rawPagination['pageSize'])
                              as num?)
                          ?.toInt() ??
                      (pageSize ?? AppConstants.reportsPageSize),
                  totalItems:
                      ((rawPagination['total_items'] ??
                                  rawPagination['totalItems'])
                              as num?)
                          ?.toInt() ??
                      items.length,
                  totalPages:
                      ((rawPagination['total_pages'] ??
                                  rawPagination['totalPages'])
                              as num?)
                          ?.toInt() ??
                      1,
                )
              : null;
          return PagedResult<Report>(items: items, pagination: pagination);
        }
        throw const FormatException('Unexpected reports response format');
      },
    );
  }

  @override
  Future<Report> getReport(String reportId) {
    return apiClient.get<Report>(
      '/reports/$reportId',
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Expected JSON object for Report');
        }
        return Report.fromJson(json);
      },
    );
  }

  @override
  Future<DownloadedFile> download(String reportId, {Report? reportHint}) async {
    final response = await apiClient.getBytes('/reports/$reportId/download');
    final rawContentType =
        response
            .headerValue('content-type')
            ?.split(';')
            .first
            .trim()
            .toLowerCase() ??
        '';

    if (reportHint != null && reportHint.format != ReportFormat.unknown) {
      final expected = reportHint.format.expectedMimeType;
      if (rawContentType.isNotEmpty && rawContentType != expected) {
        throw AppError.malformedResponse(
          'Unexpected report content type: $rawContentType (expected $expected)',
        );
      }
    }

    final mimeType = rawContentType.isNotEmpty
        ? rawContentType
        : (reportHint?.format.expectedMimeType ?? 'application/octet-stream');

    final fileName = resolveReportFileName(
      contentDisposition: response.headerValue('content-disposition'),
      report: reportHint,
      fallbackReportId: reportId,
      fallbackFormat:
          reportHint?.format ??
          (mimeType == 'text/csv' ? ReportFormat.csv : ReportFormat.pdf),
    );

    return DownloadedFile(
      bytes: response.bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  }
}

/// Riverpod provider for [ReportRepository]. Overridable in tests.
final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ApiReportRepository(apiClient: apiClient);
});
