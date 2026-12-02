import 'dart:convert';

import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'api_response.dart';
import 'error_codes.dart';

/// Attempts to decode JSON error payloads from a binary (`ResponseType.bytes`)
/// [DioException] response so standard error mapping can inspect it.
DioException decodeBytesDioErrorResponse(DioException error) {
  final data = error.response?.data;
  if (data is List<int> && data.isNotEmpty) {
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is Map<String, dynamic>) {
        return DioException(
          requestOptions: error.requestOptions,
          response: Response<dynamic>(
            requestOptions: error.requestOptions,
            data: decoded,
            headers: error.response?.headers,
            statusCode: error.response?.statusCode,
            statusMessage: error.response?.statusMessage,
          ),
          type: error.type,
          error: error.error,
          message: error.message,
        );
      }
    } catch (_) {
      // Non-JSON binary error payload; fall through to default error handling.
    }
  }
  return error;
}

/// Converts a [DioException] into a structured domain [AppError].
AppError mapDioExceptionToAppError(DioException error) {
  if (error.response?.data is Map<String, dynamic>) {
    final map = error.response!.data as Map<String, dynamic>;
    final errPayload = map['error'] as Map<String, dynamic>?;
    if (errPayload != null) {
      return AppError.fromApiResponseError(
        errPayload,
        httpStatus: error.response?.statusCode,
      );
    }

    if (map.containsKey('detail')) {
      final detail = map['detail'];
      if (detail is String) {
        final code = ApiErrorCode.fromHttpStatus(
          error.response?.statusCode,
          detail,
        );
        return AppError(
          code: code,
          message: detail,
          httpStatus: error.response?.statusCode,
          retryable: (error.response?.statusCode ?? 500) >= 500,
        );
      } else if (detail is List) {
        final details = <ApiErrorDetail>[];
        final messages = <String>[];
        for (final item in detail) {
          if (item is Map<String, dynamic>) {
            final loc = (item['loc'] as List?)?.join('.') ?? '';
            final msg = item['msg'] as String? ?? '';
            details.add(ApiErrorDetail(field: loc, issue: msg));
            messages.add(msg.isNotEmpty ? '$loc: $msg' : loc);
          }
        }
        return AppError(
          code: ApiErrorCode.validationError,
          message: messages.isNotEmpty
              ? messages.join(', ')
              : 'Validation error',
          details: details,
          httpStatus: error.response?.statusCode,
          retryable: false,
        );
      }
    }
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return AppError.timeout();
    case DioExceptionType.connectionError:
      return AppError.noConnection();
    case DioExceptionType.badResponse:
      return AppError(
        code: ApiErrorCode.unknown,
        message: 'Server returned HTTP ${error.response?.statusCode}',
        httpStatus: error.response?.statusCode,
        retryable: (error.response?.statusCode ?? 500) >= 500,
      );
    case DioExceptionType.cancel:
      return const AppError(
        code: ApiErrorCode.unknown,
        message: 'Request was cancelled',
      );
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
    default:
      return AppError.unknown(error.message ?? 'Network error occurred');
  }
}
