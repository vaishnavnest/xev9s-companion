import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/unit_formatter.dart';
import '../../../shared/widgets/app_map.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/trip_detail_provider.dart';
import 'widgets/trip_detail_map_section.dart';
import 'widgets/trip_detail_ongoing_banner.dart';
import 'widgets/trip_detail_summary_card.dart';

/// Trip detail page (/trips/:tripId) displaying route map, markers, and summary (UC-06).
class TripDetailPage extends ConsumerStatefulWidget {
  const TripDetailPage({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<TripDetailPage> createState() => _TripDetailPageState();
}

class _TripDetailPageState extends ConsumerState<TripDetailPage> {
  final AppMapController _mapController = AppMapController(autoFollow: false);
  Timer? _elapsedTicker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _elapsedTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _elapsedTicker?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _navigateBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/trips');
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicleId = ref.watch(selectedVehicleProvider);
    final isWide = MediaQuery.of(context).size.width >= 720;

    if (vehicleId == null || vehicleId.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Trip Details'),
          leading: IconButton(
            key: const Key('trip_detail_back_button'),
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _navigateBack(context),
          ),
        ),
        body: EmptyState(
          icon: Icons.directions_car_outlined,
          title: 'No vehicle selected',
          message: 'Select a vehicle to view trip details.',
          actionLabel: 'Back to Trips',
          onAction: () => context.go('/trips'),
        ),
      );
    }

    final key = TripDetailKey(vehicleId: vehicleId, tripId: widget.tripId);
    final detailAsync = ref.watch(tripDetailProvider(key));
    final mapRoute = ref.watch(tripRouteForMapProvider(key));
    final formatter = ref.watch(unitFormatterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trip Details'),
        leading: IconButton(
          key: const Key('trip_detail_back_button'),
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => _navigateBack(context),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isWide ? 1000 : double.infinity,
          ),
          child: AsyncValueView<TripDetailState>(
            value: detailAsync,
            onRetry: () => ref.read(tripDetailProvider(key).notifier).refresh(),
            data: (state) {
              if (state.isNotFound || state.detail == null) {
                return EmptyState(
                  key: const Key('trip_not_found_state'),
                  icon: Icons.search_off_rounded,
                  title: 'Trip not found',
                  message:
                      'This trip could not be found or is no longer available.',
                  actionLabel: 'Back to Trips',
                  onAction: () => context.go('/trips'),
                );
              }

              final detail = state.detail!;
              return RefreshIndicator(
                onRefresh: () =>
                    ref.read(tripDetailProvider(key).notifier).refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (detail.isOngoing)
                      TripDetailOngoingBanner(
                        detail: detail,
                        now: _now,
                        formatter: formatter,
                      ),
                    TripDetailMapSection(
                      detail: detail,
                      mapRoute: mapRoute,
                      mapController: _mapController,
                    ),
                    const SizedBox(height: 16),
                    TripDetailSummaryCard(detail: detail, formatter: formatter),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
