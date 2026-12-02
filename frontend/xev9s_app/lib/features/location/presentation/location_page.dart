import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/realtime/realtime_providers.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../shared/widgets/app_map.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/stale_banner.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../application/vehicle_location_provider.dart';
import '../domain/vehicle_location.dart';
import 'location_view_model.dart';
import 'widgets/location_connection_indicator.dart';
import 'widgets/location_info_card.dart';

/// Screen displaying the active vehicle's geographic position, status,
/// and reverse-geocoded address (UC-03).
class LocationPage extends ConsumerStatefulWidget {
  const LocationPage({super.key});

  @override
  ConsumerState<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends ConsumerState<LocationPage> {
  Timer? _ticker;
  DateTime _now = DateTime.now();
  bool _isPanelCollapsed = false;
  late final AppMapController _mapController;

  @override
  void initState() {
    super.initState();
    _mapController = AppMapController();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedVehicleId = ref.watch(selectedVehicleProvider);

    if (selectedVehicleId == null || selectedVehicleId.isEmpty) {
      return const Scaffold(
        body: Center(
          child: EmptyState(
            icon: Icons.directions_car_outlined,
            title: 'Select a vehicle',
            message: 'Please select or pair a vehicle to view its location.',
          ),
        ),
      );
    }

    final locationAsync = ref.watch(vehicleLocationProvider);
    final refreshError = ref.watch(vehicleLocationRefreshErrorProvider);
    final connectionState =
        ref.watch(realtimeConnectionStateProvider).asData?.value ??
        RealtimeConnectionState.disconnected;

    return Scaffold(
      body: AsyncValueView<VehicleLocation?>(
        value: locationAsync,
        onRetry: () => ref.read(vehicleLocationProvider.notifier).refresh(),
        data: (location) {
          if (location == null) {
            return const Center(
              child: EmptyState(
                icon: Icons.directions_car_outlined,
                title: 'Select a vehicle',
                message: 'Please select a vehicle to view its location.',
              ),
            );
          }

          if (!location.hasCoordinates) {
            return Center(
              child: EmptyState(
                icon: Icons.location_off_outlined,
                title: 'Location unavailable',
                message: "The vehicle hasn't reported a position yet",
                actionLabel: 'Retry',
                onAction: () =>
                    ref.read(vehicleLocationProvider.notifier).refresh(),
              ),
            );
          }

          final vm = LocationViewModel(location: location, now: _now);
          final position = LatLng(location.latitude!, location.longitude!);
          final mapWidget = AppMap(
            key: ValueKey('map_${location.vehicleId}'),
            center: position,
            controller: _mapController,
            markers: [
              AppMapMarker(
                point: position,
                isLive: location.isCurrent,
                title: vm.headerTitle,
              ),
            ],
          );

          return LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 720;
              final infoCard = LocationInfoCard(
                vm: vm,
                connectionState: connectionState,
                isWide: isWide,
                isCollapsed: _isPanelCollapsed,
                onRefresh: () =>
                    ref.read(vehicleLocationProvider.notifier).refresh(),
                onToggleCollapse: () =>
                    setState(() => _isPanelCollapsed = !_isPanelCollapsed),
              );

              return Column(
                children: [
                  if (!location.isCurrent)
                    StaleBanner(message: vm.offlineNoticeMessage),
                  if (refreshError != null) const LocationRefreshErrorBanner(),
                  Expanded(
                    child: isWide
                        ? Row(
                            children: [
                              Expanded(flex: 2, child: mapWidget),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 360,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(16.0),
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerLow,
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: infoCard,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Stack(
                            children: [
                              Positioned.fill(child: mapWidget),
                              Positioned(
                                left: 16,
                                right: 16,
                                bottom: 16,
                                child: infoCard,
                              ),
                            ],
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
