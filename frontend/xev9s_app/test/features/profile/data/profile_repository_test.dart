import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/features/profile/data/profile_repository.dart';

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

void main() {
  test('ApiProfileRepository getProfile parses UserProfile', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'user_id': 'u1',
          'name': 'Alex',
          'email': 'alex@example.com',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );

    final repo = ApiProfileRepository(apiClient: _clientWith(adapter));
    final profile = await repo.getProfile();

    expect(adapter.lastRequest?.method, 'GET');
    expect(adapter.lastRequest?.path, '/users/me');
    expect(profile.userId, 'u1');
    expect(profile.name, 'Alex');
  });

  test('ApiProfileRepository updateName trims name and sends PATCH', () async {
    final adapter = _StubAdapter(
      (_) => ResponseBody.fromString(
        jsonEncode({
          'user_id': 'u1',
          'name': 'Alex Updated',
          'email': 'alex@example.com',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );

    final repo = ApiProfileRepository(apiClient: _clientWith(adapter));
    final profile = await repo.updateName('  Alex Updated  ');

    expect(adapter.lastRequest?.method, 'PATCH');
    expect(adapter.lastRequest?.path, '/users/me');
    expect(adapter.lastRequest?.data, {'name': 'Alex Updated'});
    expect(profile.name, 'Alex Updated');
  });
}
