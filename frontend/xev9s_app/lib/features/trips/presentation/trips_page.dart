import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/async_value_view.dart';
import '../application/trips_provider.dart';
import '../domain/route_utils.dart';
import 'widgets/trips_filter_bar.dart';
import 'widgets/trips_list_body.dart';

/// Paginated trip history list page (/trips) with date/status filters and day grouping (UC-06).
class TripsPage extends ConsumerStatefulWidget {
  const TripsPage({super.key});

  @override
  ConsumerState<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends ConsumerState<TripsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(tripsProvider.notifier).setScreenVisible(true);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    // Best-effort: pause ongoing timer when leaving the trips screen.
    try {
      ref.read(tripsProvider.notifier).setScreenVisible(false);
    } catch (_) {
      // Container may already be disposed in tests.
    }
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (currentScroll >= maxScroll - 200) {
      ref.read(tripsProvider.notifier).loadMore();
    }
  }

  Future<void> _pickCustomDateRange(BuildContext context) async {
    final now = DateTime.now();
    final currentRange = ref.read(tripsProvider).asData?.value.dateRange;
    final initialRange =
        (currentRange?.preset == TripDatePreset.custom &&
            currentRange?.customStart != null &&
            currentRange?.customEnd != null)
        ? DateTimeRange(
            start: currentRange!.customStart!,
            end: currentRange.customEnd!,
          )
        : DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: initialRange,
    );

    if (picked != null && mounted) {
      await ref
          .read(tripsProvider.notifier)
          .setDateRange(TripDateRange.custom(picked.start, picked.end));
    }
  }

  void _handleDatePresetSelected(BuildContext context, TripDatePreset? preset) {
    final notifier = ref.read(tripsProvider.notifier);
    switch (preset) {
      case null:
        notifier.setDateRange(null);
      case TripDatePreset.today:
        notifier.setDateRange(const TripDateRange.today());
      case TripDatePreset.last7Days:
        notifier.setDateRange(const TripDateRange.last7Days());
      case TripDatePreset.last30Days:
        notifier.setDateRange(const TripDateRange.last30Days());
      case TripDatePreset.custom:
        _pickCustomDateRange(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(tripsProvider);
    final currentState = tripsAsync.asData?.value;
    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isWide ? 1000 : double.infinity,
          ),
          child: Column(
            children: [
              TripsFilterBar(
                statusFilter: currentState?.statusFilter,
                dateRange: currentState?.dateRange,
                hasActiveFilters: currentState?.hasActiveFilters ?? false,
                onStatusSelected: (status) =>
                    ref.read(tripsProvider.notifier).setStatusFilter(status),
                onDatePresetSelected: (preset) =>
                    _handleDatePresetSelected(context, preset),
                onClearFilters: () =>
                    ref.read(tripsProvider.notifier).clearFilters(),
              ),
              const Divider(height: 1),
              Expanded(
                child: AsyncValueView<TripsState>(
                  value: tripsAsync,
                  onRetry: () => ref.read(tripsProvider.notifier).refresh(),
                  isEmpty: (s) => s.items.isEmpty,
                  empty: TripsEmptyState(
                    hasActiveFilters: currentState?.hasActiveFilters ?? false,
                    onClearFilters: () =>
                        ref.read(tripsProvider.notifier).clearFilters(),
                  ),
                  data: (state) => TripsListBody(
                    state: state,
                    scrollController: _scrollController,
                    onRefresh: () => ref.read(tripsProvider.notifier).refresh(),
                    onLoadMore: () =>
                        ref.read(tripsProvider.notifier).loadMore(),
                    onTripTap: (tripId) => context.push('/trips/$tripId'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
