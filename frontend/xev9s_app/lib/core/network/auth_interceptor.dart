import 'dart:async';

import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'token_refresh_helper.dart';

enum AuthEvent { unauthenticated, tokenRefreshed }

/// Dio Interceptor handling Bearer token injection, synchronized token refresh,
/// and infinite-loop prevention.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.tokenStorage,
    required this.dio,
    this.refreshEndpoint = '/auth/refresh',
  });

  final TokenStorage tokenStorage;
  final Dio dio;
  final String refreshEndpoint;

  final _authEventController = StreamController<AuthEvent>.broadcast();
  Stream<AuthEvent> get authEvents => _authEventController.stream;

  // Single in-flight refresh future to coordinate concurrent 401s.
  Future<RefreshResult>? _refreshFuture;

  // Paths exempt from Bearer token attachment and automatic refresh.
  static const _exemptPaths = [
    '/auth/login',
    '/auth/register',
    '/auth/refresh',
  ];

  bool _isExempt(String path) =>
      _exemptPaths.any((exempt) => path.contains(exempt));

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isExempt(options.path)) {
      final token = await tokenStorage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final response = err.response;

    // Guard: Exempt endpoints or non-401 errors pass through.
    if (response?.statusCode != 401 || _isExempt(err.requestOptions.path)) {
      return handler.next(err);
    }

    // Guard against infinite retry loops.
    if (err.requestOptions.extra['isRetry'] == true) {
      await _clearTokensAndNotify();
      return handler.next(err);
    }

    if (shouldAttemptTokenRefresh(response)) {
      final newAccessToken = await _resolveFreshAccessToken(err.requestOptions);
      if (newAccessToken != null) {
        return _retryWithToken(err, newAccessToken, handler);
      }
    }

    // Refresh failed or error was UNAUTHENTICATED — clear everything.
    await _clearTokensAndNotify();
    return handler.next(err);
  }

  Future<String?> _resolveFreshAccessToken(RequestOptions options) async {
    final currentToken = await tokenStorage.getAccessToken();
    final sentHeader = options.headers['Authorization'] as String?;
    final sentToken = sentHeader?.replaceFirst('Bearer ', '').trim();

    if (currentToken != null &&
        currentToken.isNotEmpty &&
        currentToken != sentToken) {
      return currentToken;
    }

    final result = await _performSynchronizedRefresh();
    return result is RefreshSuccess ? result.accessToken : null;
  }

  Future<void> _retryWithToken(
    DioException err,
    String newAccessToken,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      final requestOptions = err.requestOptions;
      requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
      requestOptions.extra['isRetry'] = true;

      // Standalone Dio instance avoids QueuedInterceptor re-entry deadlocks.
      final retryDio = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: dio.options.connectTimeout,
          receiveTimeout: dio.options.receiveTimeout,
        ),
      );
      retryDio.httpClientAdapter = dio.httpClientAdapter;

      final retriedResponse = await retryDio.fetch(requestOptions);
      return handler.resolve(retriedResponse);
    } on DioException catch (retryErr) {
      if (retryErr.response?.statusCode == 401) {
        await _clearTokensAndNotify();
      }
      return handler.next(retryErr);
    }
  }

  Future<void> _clearTokensAndNotify() async {
    await tokenStorage.clearTokens();
    _authEventController.add(AuthEvent.unauthenticated);
  }

  Future<RefreshResult> _performSynchronizedRefresh() {
    if (_refreshFuture != null) {
      return _refreshFuture!;
    }

    final future = executeTokenRefresh(
      dio: dio,
      tokenStorage: tokenStorage,
      refreshEndpoint: refreshEndpoint,
      onRefreshed: () => _authEventController.add(AuthEvent.tokenRefreshed),
    );
    _refreshFuture = future;
    return future.whenComplete(() {
      _refreshFuture = null;
    });
  }

  void dispose() {
    _authEventController.close();
  }
}
