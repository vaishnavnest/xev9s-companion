import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/features/analytics/data/analytics_repository.dart';
import 'package:xev9s_app/features/analytics/domain/analytics_summary.dart';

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

void main() {
  test('ApiAnalyticsRepository getSummary requests endpoint and parses AnalyticsSummary', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'period': {
            'type': 'WEEK',
            'from': '2026-11-23T00:00:00Z',
            'to': '2026-11-29T23:59:59Z',
          },
          'summary': {
            'trip_count': 4,
            'total_distance_km': 120.5,
            'total_energy_kwh': 22.0,
          },
          'trend': {
            'granularity': 'day',
            'points': [
              {
                'date': '2026-11-24T00:00:00Z',
                'energy_kwh': 10.0,
                'distance_km': 50.0,
              },
            ],
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );

    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:4012'))
      ..httpClientAdapter = adapter;
    final repo = ApiAnalyticsRepository(apiClient: ApiClient(dio: dio));

    final summary = await repo.getSummary(
      'veh_1',
      const AnalyticsQuery.preset(AnalyticsPeriodType.week),
    );

    expect(adapter.lastRequest?.path, '/vehicles/veh_1/analytics/summary');
    expect(adapter.lastRequest?.queryParameters['period'], 'WEEK');
    expect(summary.metrics.tripCount, 4);
    expect(summary.metrics.totalDistanceKm, 120.5);
    expect(summary.trend.granularity, Granularity.day);
    expect(summary.trend.points.length, 1);
  });
}
