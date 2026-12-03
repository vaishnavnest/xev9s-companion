import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/features/reports/data/report_repository.dart';
import 'package:xev9s_app/features/reports/domain/report.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ApiClient _clientWith(_StubAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:4012'))
    ..httpClientAdapter = adapter;
  return ApiClient(dio: dio);
}

Map<String, dynamic> _reportJson({
  String id = 'rep_1',
  String status = 'completed',
  String format = 'pdf',
}) => {
  'report_id': id,
  'vehicle_id': 'veh_1',
  'report_type': 'trip',
  'format': format,
  'from': '2026-11-01T00:00:00Z',
  'to': '2026-11-30T23:59:59Z',
  'status': status,
  'requested_at': '2026-11-30T10:00:00Z',
};

void main() {
  test('requestReport posts payload and parses Report', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode(_reportJson(status: 'requested')),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));

    final result = await repo.requestReport(
      CreateReportInput(
        vehicleId: 'veh_1',
        reportType: ReportType.trip,
        format: ReportFormat.pdf,
        from: DateTime.utc(2026, 11, 1),
        to: DateTime.utc(2026, 11, 30),
      ),
    );

    expect(adapter.lastRequest?.method, 'POST');
    expect(adapter.lastRequest?.path, '/reports');
    expect(result.reportId, 'rep_1');
    expect(result.status, ReportStatus.requested);
  });

  test('listReports parses paginated map response and sends filters', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'reports': [_reportJson(id: 'rep_2')],
          'pagination': {
            'page': 2,
            'page_size': 10,
            'total_items': 15,
            'total_pages': 2,
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));

    final result = await repo.listReports(
      vehicleId: 'veh_1',
      status: ReportStatus.completed,
      page: 2,
      pageSize: 10,
    );

    expect(adapter.lastRequest?.path, '/reports');
    expect(adapter.lastRequest?.queryParameters['vehicle_id'], 'veh_1');
    expect(adapter.lastRequest?.queryParameters['status'], 'completed');
    expect(adapter.lastRequest?.queryParameters['page'], 2);
    expect(result.items.single.reportId, 'rep_2');
    expect(result.pagination?.totalItems, 15);
    expect(result.pagination?.totalPages, 2);
  });

  test('listReports parses bare list response', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode([_reportJson(id: 'rep_3')]),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));

    final result = await repo.listReports();
    expect(result.items.single.reportId, 'rep_3');
    expect(result.pagination, isNull);
  });

  test('getReport fetches single report by id', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode(_reportJson(id: 'rep_9')),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));

    final report = await repo.getReport('rep_9');
    expect(adapter.lastRequest?.path, '/reports/rep_9');
    expect(report.reportId, 'rep_9');
  });

  test('download returns DownloadedFile with resolved filename and mimeType', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromBytes(
        [1, 2, 3, 4],
        200,
        headers: {
          Headers.contentTypeHeader: ['application/pdf'],
          'content-disposition': ['attachment; filename="trip-nov.pdf"'],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));
    final hint = Report.fromJson(_reportJson());

    final file = await repo.download('rep_1', reportHint: hint);
    expect(adapter.lastRequest?.path, '/reports/rep_1/download');
    expect(file.bytes, [1, 2, 3, 4]);
    expect(file.mimeType, 'application/pdf');
    expect(file.fileName, 'trip-nov.pdf');
  });

  test('download throws AppError when content-type mismatches reportHint', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromBytes(
        [1, 2, 3],
        200,
        headers: {
          Headers.contentTypeHeader: ['text/csv'],
        },
      ),
    );
    final repo = ApiReportRepository(apiClient: _clientWith(adapter));
    final hint = Report.fromJson(_reportJson(format: 'pdf'));

    expect(
      () => repo.download('rep_1', reportHint: hint),
      throwsA(isA<AppError>()),
    );
  });
}
