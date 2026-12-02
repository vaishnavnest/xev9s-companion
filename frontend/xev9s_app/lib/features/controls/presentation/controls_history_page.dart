import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import 'providers/command_history_provider.dart';
import 'widgets/controls_history_filters.dart';
import 'widgets/controls_history_item_card.dart';

/// Command history screen displaying paginated remote commands (UC-05).
class ControlsHistoryPage extends ConsumerStatefulWidget {
  const ControlsHistoryPage({super.key});

  @override
  ConsumerState<ControlsHistoryPage> createState() =>
      _ControlsHistoryPageState();
}

class _ControlsHistoryPageState extends ConsumerState<ControlsHistoryPage> {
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
      ref.read(commandHistoryProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleId = ref.watch(selectedVehicleProvider);
    final historyAsync = ref.watch(commandHistoryProvider);

    if (vehicleId == null || vehicleId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Command History')),
        body: const Center(child: Text('No vehicle selected')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Command History')),
      body: AsyncValueView<CommandHistoryState>(
        value: historyAsync,
        data: (state) {
          final notifier = ref.read(commandHistoryProvider.notifier);
          return Column(
            children: [
              ControlsHistoryFilters(
                statusFilter: state.statusFilter,
                typeFilter: state.typeFilter,
                onStatusChanged: notifier.setStatusFilter,
                onTypeChanged: notifier.setTypeFilter,
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: notifier.refresh,
                  child: _buildListContent(context, state),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildListContent(BuildContext context, CommandHistoryState state) {
    if (state.items.isEmpty) {
      final hasActiveFilter =
          state.statusFilter != null || state.typeFilter != null;
      return EmptyState(
        title: hasActiveFilter ? 'No matching commands' : 'No commands yet',
        message: hasActiveFilter
            ? 'Try adjusting or clearing your filters to see past commands.'
            : 'Commands dispatched from Remote Controls will appear here.',
        actionLabel: hasActiveFilter ? 'Clear filters' : null,
        onAction: hasActiveFilter
            ? () {
                ref.read(commandHistoryProvider.notifier).setStatusFilter(null);
                ref.read(commandHistoryProvider.notifier).setTypeFilter(null);
              }
            : null,
      );
    }

    final itemCount = state.items.length + (state.hasMore ? 1 : 0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView.separated(
          key: const PageStorageKey('command-history-list'),
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: itemCount,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            if (index == state.items.length) {
              return _buildLoadMoreFooter(state);
            }
            return ControlsHistoryItemCard(command: state.items[index]);
          },
        ),
      ),
    );
  }

  Widget _buildLoadMoreFooter(CommandHistoryState state) {
    if (state.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            const Text('Failed to load more commands'),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('retry-load-more'),
              onPressed: () =>
                  ref.read(commandHistoryProvider.notifier).retryLoadMore(),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return const Padding(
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
}
