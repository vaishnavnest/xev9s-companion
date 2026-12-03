import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response_parser.dart';

Response<dynamic> _resp(dynamic data, {int statusCode = 200}) {
  return Response<dynamic>(
    requestOptions: RequestOptions(path: '/test'),
    data: data,
    statusCode: statusCode,
  );
}

void main() {
  test('BytesResponse headerValue performs case-insensitive lookup', () {
    final res = BytesResponse(
      bytes: Uint8List.fromList([1, 2]),
      headers: {
        'Content-Type': ['application/pdf'],
        'Empty': [],
      },
      statusCode: 200,
    );

    expect(res.headerValue('content-type'), 'application/pdf');
    expect(res.headerValue('empty'), isNull);
    expect(res.headerValue('x-missing'), isNull);
  });

  test('unwrapApiEnvelope extracts data and meta on success: true', () {
    final (payload, meta) = unwrapApiEnvelope(
      _resp({
        'success': true,
        'data': {'id': 1},
        'meta': {
          'pagination': {
            'page': 1,
            'pageSize': 20,
            'totalItems': 1,
            'totalPages': 1,
          },
        },
      }),
    );

    expect(payload, {'id': 1});
    expect(meta?.pagination?.totalItems, 1);
  });

  test('unwrapApiEnvelope throws AppError on success: false', () {
    expect(
      () => unwrapApiEnvelope(
        _resp({
          'success': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Missing'},
        }, statusCode: 404),
      ),
      throwsA(isA<AppError>()),
    );

    expect(
      () => unwrapApiEnvelope(_resp({'success': false})),
      throwsA(isA<AppError>()),
    );
  });

  test('unwrapApiEnvelope throws AppError on non-map/non-list body', () {
    expect(() => unwrapApiEnvelope(_resp('plain text')), throwsA(isA<AppError>()));
  });

  test('parsePagedPayload handles List and Map payloads', () {
    final fromList = parsePagedPayload<int>(
      [1, 2],
      null,
      (v) => v as int,
    );
    expect(fromList.items, [1, 2]);
    expect(fromList.pagination, isNull);

    final fromMap = parsePagedPayload<String>(
      {
        'sessions': ['a', 'b'],
        'pagination': {
          'page': 2,
          'page_size': 10,
          'total_items': 12,
          'total_pages': 2,
        },
      },
      null,
      (v) => v as String,
    );
    expect(fromMap.items, ['a', 'b']);
    expect(fromMap.pagination?.page, 2);
    expect(fromMap.pagination?.totalItems, 12);
  });

  test('parsePagedPayload throws AppError on invalid payload', () {
    expect(
      () => parsePagedPayload<int>({'foo': 'bar'}, null, (v) => v as int),
      throwsA(isA<AppError>()),
    );
    expect(
      () => parsePagedPayload<int>('bad', null, (v) => v as int),
      throwsA(isA<AppError>()),
    );
  });
}
