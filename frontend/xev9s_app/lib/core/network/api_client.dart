import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'api_error_mapper.dart';
import 'api_exception.dart';
import 'api_response.dart';
import 'api_response_parser.dart';
import 'auth_interceptor.dart';

export 'api_response_parser.dart' show BytesResponse;

/// Central HTTP Client for communicating with the XEV 9S Companion Platform API.
class ApiClient {
  ApiClient({String? baseUrl, Dio? dio, TokenStorage? tokenStorage})
    : _dio =
          dio ??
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
      _authInterceptor = AuthInterceptor(tokenStorage: tokenStorage, dio: _dio);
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
  }) {
    return _send<T>(
      () => _dio.get(
        path,
        queryParameters: query,
        options: Options(headers: headers),
      ),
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
        options: Options(headers: headers, responseType: ResponseType.bytes),
      );
    } on DioException catch (e) {
      throw mapDioExceptionToAppError(decodeBytesDioErrorResponse(e));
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

  Future<T> post<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) {
    return _send<T>(
      () => _dio.post(
        path,
        data: body,
        options: Options(headers: headers),
      ),
      (json, _) => parse(json),
    );
  }

  Future<T> put<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) {
    return _send<T>(() => _dio.put(path, data: body), (json, _) => parse(json));
  }

  Future<T> patch<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) {
    return _send<T>(
      () => _dio.patch(path, data: body),
      (json, _) => parse(json),
    );
  }

  Future<T> delete<T>(
    String path, {
    Object? body,
    required T Function(Object? json) parse,
  }) {
    return _send<T>(
      () => _dio.delete(path, data: body),
      (json, _) => parse(json),
    );
  }

  Future<PagedResult<T>> getPaged<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(Object? json) parseItem,
  }) {
    return _send<PagedResult<T>>(
      () => _dio.get(path, queryParameters: query),
      (json, meta) => parsePagedPayload(json, meta, parseItem),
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
      throw mapDioExceptionToAppError(e);
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.unknown(e.toString());
    }

    final (payload, meta) = unwrapApiEnvelope(response);
    try {
      return parse(payload, meta);
    } catch (e) {
      if (e is AppError) rethrow;
      throw AppError.malformedResponse('Failed to parse response payload: $e');
    }
  }
}
