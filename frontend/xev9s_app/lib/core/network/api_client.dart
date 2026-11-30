import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';
import 'api_response.dart';
import 'auth_interceptor.dart';
import 'error_codes.dart';

/// Raw binary HTTP response returned by [ApiClient.getBytes].
class BytesResponse {
  const BytesResponse({
    required this.bytes,
    required this.headers,
    this.statusCode,
  });

  final Uint8List bytes;
  final Map<String, List<String>> headers;
  final int? statusCode;

  /// Case-insensitive lookup for the first header value matching [name].
  String? headerValue(String name) {
    final lower = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower && entry.value.isNotEmpty) {
        return entry.value.first;
      }
    }
    return null;
  }
}

/// Central HTTP Client for communicating with the XEV 9S Companion Platform API.
class ApiClient {
  ApiClient({
    String? baseUrl,
    Dio? dio,
    TokenStorage? tokenStorage,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            ) {
    if (tokenStorage != null) {
      _authInterceptor = AuthInterceptor(
        tokenStorage: tokenStorage,
        dio: _dio,
      );
      _dio.interceptors.add(_authInterceptor!);
    }
  }

  final Dio _dio;
  AuthInterceptor? _authInterceptor;

  Dio get dio => _dio;
  Stream<AuthEvent>? get authEvents => _authInterceptor?.authEvents;

  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    return _send<T>(
      () => _dio.get(path, queryParameters: query, options: Options(headers: headers)),
      (json, _) => parse(json),
    );
  }

  /// Performs a GET request expecting a binary payload (e.g. PDF/CSV download).
  /// Never logs response bodies.
  Future<BytesResponse> getBytes(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
  }) async {
    Response<List<int>> response;
    try {
      response = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
        ),
      );
    } on DioException catch (e) {
      throw _handleDioError(_decodeBytesErrorResponse(e));
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.unknown(e.toString());
    }

    final raw = response.data;
    if (raw == null) {
      throw AppError.malformedResponse('Received empty binary response');
    }
    final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
    return BytesResponse(
      bytes: bytes,
      headers: response.headers.map,
      statusCode: response.statusCode,
    );
  }

  DioException _decodeBytesErrorResponse(DioException error) {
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

  Future<T> post<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    return _send<T>(
      () => _dio.post(path, data: body, options: Options(headers: headers)),
      (json, _) => parse(json),
    );
  }

  Future<T> put<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) async {
    return _send<T>(
      () => _dio.put(path, data: body),
      (json, _) => parse(json),
    );
  }

  Future<T> patch<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) async {
    return _send<T>(
      () => _dio.patch(path, data: body),
      (json, _) => parse(json),
    );
  }

  Future<T> delete<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) async {
    return _send<T>(
      () => _dio.delete(path, data: body),
      (json, _) => parse(json),
    );
  }

  Future<PagedResult<T>> getPaged<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(Object? json) parseItem,
  }) async {
    return _send<PagedResult<T>>(
      () => _dio.get(path, queryParameters: query),
      (json, meta) {
        List<dynamic> itemsList;
        Pagination? pagination = meta?.pagination;
        if (json is List) {
          itemsList = json;
        } else if (json is Map<String, dynamic>) {
          final rawList = json['items'] ?? json['telemetry'] ?? json['sessions'];
          if (rawList is! List) {
            throw AppError.malformedResponse(
              'Expected list data for paginated response, got ${json.runtimeType}',
            );
          }
          itemsList = rawList;
          if (pagination == null) {
            final pagMap = json['pagination'] is Map<String, dynamic>
                ? json['pagination'] as Map<String, dynamic>
                : json;
            if (pagMap.containsKey('page') ||
                pagMap.containsKey('totalPages') ||
                pagMap.containsKey('total_pages')) {
              pagination = Pagination(
                page: (pagMap['page'] as num?)?.toInt() ?? 1,
                pageSize: ((pagMap['pageSize'] ?? pagMap['page_size']) as num?)
                        ?.toInt() ??
                    20,
                totalItems: ((pagMap['totalItems'] ??
                            pagMap['total_items'] ??
                            pagMap['total']) as num?)
                        ?.toInt() ??
                    itemsList.length,
                totalPages:
                    ((pagMap['totalPages'] ?? pagMap['total_pages']) as num?)
                            ?.toInt() ??
                        1,
              );
            }
          }
        } else {
          throw AppError.malformedResponse(
            'Expected list data for paginated response, got ${json.runtimeType}',
          );
        }
        final items = itemsList.map(parseItem).toList();
        return PagedResult<T>(
          items: items,
          pagination: pagination,
        );
      },
    );
  }

  Future<R> _send<R>(
    Future<Response<dynamic>> Function() request,
    R Function(Object? json, ApiMeta? meta) parse,
  ) async {
    Response<dynamic> response;
    try {
      response = await request();
    } on DioException catch (e) {
      throw _handleDioError(e);
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.unknown(e.toString());
    }

    final data = response.data;
    if (data is! Map<String, dynamic> && data is! List) {
      throw AppError.malformedResponse(
        'Expected JSON object or list, received unexpected response body: ${data.runtimeType}',
      );
    }
    Object? payload;
    ApiMeta? meta;

    if (data is Map<String, dynamic> && data.containsKey('success') && data['success'] is bool) {
      final success = data['success'] as bool;
      if (!success) {
        final errorJson = data['error'] as Map<String, dynamic>?;
        if (errorJson != null) {
          throw AppError.fromApiResponseError(
            errorJson,
            httpStatus: response.statusCode,
          );
        }
        throw AppError.malformedResponse(
          'Response indicated failure but provided no error payload',
        );
      }
      payload = data['data'];
      final rawMeta = data['meta'] as Map<String, dynamic>?;
      meta = rawMeta != null ? ApiMeta.fromJson(rawMeta) : null;
    } else {
      payload = data;
    }

    try {
      return parse(payload, meta);
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.malformedResponse('Failed to parse response payload: $e');
    }
  }

  AppError _handleDioError(DioException error) {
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
          final code = ApiErrorCode.fromHttpStatus(error.response?.statusCode, detail);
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
            message: messages.isNotEmpty ? messages.join(', ') : 'Validation error',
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
}
