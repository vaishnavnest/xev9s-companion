import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../vehicles/domain/vehicle_status.dart';
import 'charging_display_helpers.dart';
import 'providers/charging_sessions_provider.dart';
import 'widgets/charging_session_card.dart';
import 'widgets/charging_sessions_filter_bar.dart';

/// Charging session history list page (/charging/sessions) with status filters and infinite scroll.
class ChargingSessionsPage extends ConsumerStatefulWidget {
  const ChargingSessionsPage({super.key});

  @override
  ConsumerState<ChargingSessionsPage> createState() =>
      _ChargingSessionsPageState();
}

class _ChargingSessionsPageState extends ConsumerState<ChargingSessionsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (currentScroll >= maxScroll - 200) {
      ref.read(chargingSessionsProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(chargingSessionsProvider);
    final currentFilter = sessionsAsync.hasValue
        ? sessionsAsync.value!.statusFilter
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Charging History'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/charging'),
        ),
      ),
      body: Column(
        children: [
          ChargingSessionsFilterBar(
            currentFilter: currentFilter,
            onFilterSelected: (filter) =>
                ref.read(chargingSessionsProvider.notifier).setFilter(filter),
          ),
          const Divider(height: 1),
          Expanded(
            child: AsyncValueView<ChargingSessionsState>(
              value: sessionsAsync,
              onRetry: () =>
                  ref.read(chargingSessionsProvider.notifier).refresh(),
              isEmpty: (state) => state.items.isEmpty,
              empty: _buildEmptyState(currentFilter),
              data: (state) => RefreshIndicator(
                onRefresh: () =>
                    ref.read(chargingSessionsProvider.notifier).refresh(),
                child: ListView.separated(
                  key: const Key('sessions_list_view'),
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount:
                      state.items.length +
                      (state.isLoadingMore ? 1 : 0) +
                      (state.loadMoreError != null ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    if (index < state.items.length) {
                      final session = state.items[index];
                      return ChargingSessionCard(
                        session: session,
                        onTap: () => context.go(
                          '/charging/sessions/${session.sessionId}',
                        ),
                      );
                    }
                    if (state.isLoadingMore) {
                      return const Padding(
                        key: Key('pagination_loader'),
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    if (state.loadMoreError != null) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Failed to load more sessions.'),
                            TextButton(
                              key: const Key('retry_load_more_button'),
                              onPressed: () => ref
                                  .read(chargingSessionsProvider.notifier)
                                  .loadMore(),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ChargingState? filter) {
    final hasFilter = filter != null;
    return Center(
      child: EmptyState(
        key: const Key('sessions_empty_state'),
        title: hasFilter
            ? 'No ${ChargingDisplayHelpers.stateLabel(filter).toLowerCase()} sessions'
            : 'No charging sessions yet',
        message: hasFilter
            ? 'Try selecting a different filter or clearing active filters.'
            : 'Plug in your XEV 9S to start recording charging sessions.',
        actionLabel: hasFilter ? 'Clear filter' : null,
        onAction: hasFilter
            ? () => ref.read(chargingSessionsProvider.notifier).setFilter(null)
            : null,
      ),
    );
  }
}
