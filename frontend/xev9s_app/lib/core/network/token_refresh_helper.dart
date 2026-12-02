import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'error_codes.dart';

/// Sealed result for [executeTokenRefresh] so callers can distinguish success
/// from failure without relying on a bare null return.
sealed class RefreshResult {}

class RefreshSuccess extends RefreshResult {
  RefreshSuccess(this.accessToken);
  final String accessToken;
}

/// Refresh call failed — either a network error (timeout, no connection) or
/// a server-side rejection (401 from /auth/refresh).
class RefreshFailure extends RefreshResult {
  RefreshFailure({required this.isNetworkError});
  final bool isNetworkError;
}

/// Determines whether a 401 [response] should trigger a token refresh attempt.
bool shouldAttemptTokenRefresh(Response<dynamic>? response) {
  final statusCode = response?.statusCode;
  final data = response?.data;
  String? errorCode;
  if (data is Map<String, dynamic>) {
    final errorObj = data['error'];
    if (errorObj is Map<String, dynamic>) {
      errorCode = errorObj['code'] as String?;
    }
  }

  final parsedCode = ApiErrorCode.fromString(errorCode);
  final isExplicitUnauth =
      parsedCode == ApiErrorCode.unauthenticated &&
      !(data is Map<String, dynamic> &&
          (data['detail'] as String? ?? '').toLowerCase().contains('token'));

  return (parsedCode == ApiErrorCode.tokenExpired || statusCode == 401) &&
      !isExplicitUnauth;
}

/// Executes a single token refresh request using a standalone interceptor-free [Dio].
Future<RefreshResult> executeTokenRefresh({
  required Dio dio,
  required TokenStorage tokenStorage,
  required String refreshEndpoint,
  required void Function() onRefreshed,
}) async {
  final refreshToken = await tokenStorage.getRefreshToken();
  if (refreshToken == null || refreshToken.isEmpty) {
    return RefreshFailure(isNetworkError: false);
  }

  // Intentionally created WITHOUT any interceptors so the refresh call can
  // never re-enter AuthInterceptor's queue and loop.
  final refreshDio = Dio(
    BaseOptions(
      baseUrl: dio.options.baseUrl,
      headers: {'Content-Type': 'application/json'},
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  refreshDio.httpClientAdapter = dio.httpClientAdapter;

  try {
    final response = await refreshDio.post<Map<String, dynamic>>(
      refreshEndpoint,
      data: {'refresh_token': refreshToken, 'refreshToken': refreshToken},
    );

    final respBody = response.data;
    if (respBody != null) {
      final map =
          (respBody['success'] == true &&
              respBody['data'] is Map<String, dynamic>)
          ? respBody['data'] as Map<String, dynamic>
          : respBody;
      final newAccessToken =
          (map['access_token'] ?? map['accessToken']) as String?;
      final newRefreshToken =
          (map['refresh_token'] ?? map['refreshToken']) as String?;

      if (newAccessToken != null && newRefreshToken != null) {
        await tokenStorage.saveTokens(
          accessToken: newAccessToken,
          refreshToken: newRefreshToken,
        );
        onRefreshed();
        return RefreshSuccess(newAccessToken);
      }
    }

    return RefreshFailure(isNetworkError: false);
  } on DioException catch (e) {
    final isNetworkErr =
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError;
    return RefreshFailure(isNetworkError: isNetworkErr);
  } catch (_) {
    return RefreshFailure(isNetworkError: false);
  }
}
