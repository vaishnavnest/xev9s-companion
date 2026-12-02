import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers.dart';
import '../domain/analytics_summary.dart';

/// Abstract contract for Driving & Energy analytics operations (UC-07).
abstract class AnalyticsRepository {
  Future<AnalyticsSummary> getSummary(String vehicleId, AnalyticsQuery query);
}

/// Production implementation of [AnalyticsRepository] backed by [ApiClient].
class ApiAnalyticsRepository implements AnalyticsRepository {
  ApiAnalyticsRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<AnalyticsSummary> getSummary(String vehicleId, AnalyticsQuery query) {
    return apiClient.get<AnalyticsSummary>(
      '/vehicles/$vehicleId/analytics/summary',
      query: query.toQueryParameters(),
      parse: (json) {
        if (json is! Map<String, dynamic>) {
          throw const FormatException(
            'Expected JSON object for AnalyticsSummary',
          );
        }
        return AnalyticsSummary.fromJson(json);
      },
    );
  }
}

/// Riverpod provider for [AnalyticsRepository]. Overridable in tests.
final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ApiAnalyticsRepository(apiClient: apiClient);
});
