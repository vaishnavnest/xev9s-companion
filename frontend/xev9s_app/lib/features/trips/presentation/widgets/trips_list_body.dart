import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/empty_state.dart';
import '../../application/trips_provider.dart';
import '../trips_view_model.dart';
import 'trip_row_card.dart';

/// Day-grouped, pull-to-refresh list body for [TripsPage] with pagination
/// loader and inline retry support.
class TripsListBody extends StatelessWidget {
  const TripsListBody({
    super.key,
    required this.state,
    required this.scrollController,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onTripTap,
  });

  final TripsState state;
  final ScrollController scrollController;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;
  final ValueChanged<String> onTripTap;

  @override
  Widget build(BuildContext context) {
    final groups = TripsViewModel.groupTripsByDay(state.items);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        key: const PageStorageKey<String>('trips_list_view'),
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8, left: 4),
              child: Semantics(
                header: true,
                child: Text(
                  group.header,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            for (final trip in group.trips) ...[
              TripRowCard(trip: trip, onTap: () => onTripTap(trip.tripId)),
              const SizedBox(height: 8),
            ],
          ],
          if (state.isLoadingMore)
            const Padding(
              key: Key('trips_pagination_loader'),
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Failed to load more trips.'),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('trips_retry_load_more'),
                    onPressed: onLoadMore,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Empty state widget rendered when no trips are available for the current
/// filter selection.
class TripsEmptyState extends StatelessWidget {
  const TripsEmptyState({
    super.key,
    required this.hasActiveFilters,
    required this.onClearFilters,
  });

  final bool hasActiveFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    if (hasActiveFilters) {
      return EmptyState(
        key: const Key('trips_empty_filtered'),
        icon: Icons.filter_list_off_rounded,
        title: 'No trips match these filters',
        message: 'Try adjusting the date range or status filter.',
        actionLabel: 'Clear filters',
        onAction: onClearFilters,
      );
    }

    return const EmptyState(
      key: Key('trips_empty_all'),
      icon: Icons.route_outlined,
      title: 'No trips yet',
      message:
          'Your completed and ongoing trips will appear here after driving.',
    );
  }
}
