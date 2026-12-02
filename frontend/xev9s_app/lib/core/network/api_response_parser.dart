import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'api_response.dart';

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

/// Validates and unwraps the standard `{ success, data, meta, error }` API
/// envelope (or returns raw JSON object/list payloads directly).
(Object? payload, ApiMeta? meta) unwrapApiEnvelope(Response<dynamic> response) {
  final data = response.data;
  if (data is! Map<String, dynamic> && data is! List) {
    throw AppError.malformedResponse(
      'Expected JSON object or list, received unexpected response body: ${data.runtimeType}',
    );
  }

  if (data is Map<String, dynamic> &&
      data.containsKey('success') &&
      data['success'] is bool) {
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
    final rawMeta = data['meta'] as Map<String, dynamic>?;
    return (data['data'], rawMeta != null ? ApiMeta.fromJson(rawMeta) : null);
  }

  return (data, null);
}

/// Parses a paginated list payload (`List`, `{items: ...}`, `{telemetry: ...}`,
/// or `{sessions: ...}`) along with optional [Pagination] metadata.
PagedResult<T> parsePagedPayload<T>(
  Object? json,
  ApiMeta? meta,
  T Function(Object? json) parseItem,
) {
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
          pageSize:
              ((pagMap['pageSize'] ?? pagMap['page_size']) as num?)?.toInt() ??
              20,
          totalItems:
              ((pagMap['totalItems'] ??
                          pagMap['total_items'] ??
                          pagMap['total'])
                      as num?)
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

  return PagedResult<T>(
    items: itemsList.map(parseItem).toList(),
    pagination: pagination,
  );
}
