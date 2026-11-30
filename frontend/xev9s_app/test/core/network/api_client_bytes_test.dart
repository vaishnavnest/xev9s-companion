import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/error_codes.dart';

class _MockDio extends Mock implements Dio {}

void main() {
  late _MockDio mockDio;
  late ApiClient apiClient;

  setUpAll(() {
    registerFallbackValue(Options());
  });

  setUp(() {
    mockDio = _MockDio();
    apiClient = ApiClient(dio: mockDio);
  });

  test('getBytes returns bytes and headers on 200', () async {
    final payload = Uint8List.fromList([37, 80, 68, 70]); // %PDF
    when(
      () => mockDio.get<List<int>>(
        '/reports/r1/download',
        queryParameters: any(named: 'queryParameters'),
        options: any(named: 'options'),
      ),
    ).thenAnswer(
      (_) async => Response<List<int>>(
        requestOptions: RequestOptions(path: '/reports/r1/download'),
        data: payload,
        statusCode: 200,
        headers: Headers.fromMap({
          'content-type': ['application/pdf'],
          'content-disposition': ['attachment; filename="test.pdf"'],
        }),
      ),
    );

    final result = await apiClient.getBytes('/reports/r1/download');

    expect(result.bytes, payload);
    expect(result.headerValue('Content-Type'), 'application/pdf');
    expect(
      result.headerValue('Content-Disposition'),
      'attachment; filename="test.pdf"',
    );
  });

  test('getBytes maps 409 JSON bytes error to AppError.reportNotReady', () async {
    final errBytes = utf8.encode(
      jsonEncode({
        'error': {
          'code': 'REPORT_NOT_READY',
          'message': 'Report is not ready yet.',
          'retryable': true,
        },
      }),
    );

    final reqOptions = RequestOptions(path: '/reports/r1/download');
    when(
      () => mockDio.get<List<int>>(
        '/reports/r1/download',
        queryParameters: any(named: 'queryParameters'),
        options: any(named: 'options'),
      ),
    ).thenThrow(
      DioException(
        requestOptions: reqOptions,
        type: DioExceptionType.badResponse,
        response: Response<List<int>>(
          requestOptions: reqOptions,
          data: errBytes,
          statusCode: 409,
        ),
      ),
    );

    await expectLater(
      apiClient.getBytes('/reports/r1/download'),
      throwsA(
        isA<AppError>()
            .having((e) => e.code, 'code', ApiErrorCode.reportNotReady)
            .having((e) => e.httpStatus, 'httpStatus', 409),
      ),
    );
  });
}
