import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_response.dart';
import '../data/notification_repository.dart';
import '../domain/app_notification.dart';
import 'notifications_state.dart';

Future<NotificationsState> fetchNotificationsPage({
  required NotificationRepository repository,
  required int page,
  required NotificationsFilters filters,
  required String? selectedVehicleId,
}) async {
  final PagedResult<AppNotification> result = await repository.list(
    vehicleId: filters.currentVehicleOnly ? selectedVehicleId : null,
    read: filters.unreadOnly ? false : null,
    category: filters.category,
    page: page,
    pageSize: AppConstants.notificationsPageSize,
  );

  final pagination = result.pagination;
  final hasMore = pagination != null
      ? page < pagination.totalPages
      : result.items.length >= AppConstants.notificationsPageSize;

  return NotificationsState(
    items: List<AppNotification>.unmodifiable(result.items),
    page: page,
    hasMore: hasMore,
    isLoadingMore: false,
    filters: filters,
  );
}

Future<NotificationsState> refreshNotificationsFirstPage({
  required NotificationRepository repository,
  required NotificationsState current,
  required String? selectedVehicleId,
}) async {
  try {
    final refreshed = await fetchNotificationsPage(
      repository: repository,
      page: 1,
      filters: current.filters,
      selectedVehicleId: selectedVehicleId,
    );
    return refreshed.copyWith(liveInsertCount: current.liveInsertCount);
  } catch (e) {
    return current.copyWith(error: e);
  }
}

Future<NotificationsState?> resyncNotificationsFirstPage({
  required NotificationRepository repository,
  required NotificationsState current,
  required String? selectedVehicleId,
}) async {
  try {
    final firstPage = await fetchNotificationsPage(
      repository: repository,
      page: 1,
      filters: current.filters,
      selectedVehicleId: selectedVehicleId,
    );
    final merged = mergeFirstPageNotifications(firstPage.items, current.items);
    final hasMore = current.page > 1 ? current.hasMore : firstPage.hasMore;
    return current.copyWith(items: merged, hasMore: hasMore, clearError: true);
  } catch (_) {
    return null;
  }
}

Future<NotificationsState> loadNextNotificationsPage({
  required NotificationRepository repository,
  required NotificationsState current,
  required String? selectedVehicleId,
}) async {
  try {
    final nextPage = current.page + 1;
    final fetched = await fetchNotificationsPage(
      repository: repository,
      page: nextPage,
      filters: current.filters,
      selectedVehicleId: selectedVehicleId,
    );
    return current.copyWith(
      items: appendUniqueNotifications(current.items, fetched.items),
      page: nextPage,
      hasMore: fetched.hasMore,
      isLoadingMore: false,
      clearError: true,
    );
  } catch (e) {
    return current.copyWith(isLoadingMore: false, error: e);
  }
}
