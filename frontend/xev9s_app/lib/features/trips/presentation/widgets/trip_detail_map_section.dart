import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/app_map.dart';
import '../../application/trip_detail_provider.dart';
import '../../domain/trip_detail.dart';
import 'trip_detail_map_markers.dart';

/// Route map section for [TripDetailPage], rendering start/end/ongoing markers
/// or a fallback unavailable card when no GPS route points exist.
class TripDetailMapSection extends StatefulWidget {
  const TripDetailMapSection({
    super.key,
    required this.detail,
    required this.mapRoute,
    required this.mapController,
  });

  final TripDetail detail;
  final TripMapRouteData? mapRoute;
  final AppMapController mapController;

  @override
  State<TripDetailMapSection> createState() => _TripDetailMapSectionState();
}

class _TripDetailMapSectionState extends State<TripDetailMapSection> {
  String? _fittedTripKey;

  @override
  Widget build(BuildContext context) {
    final points = widget.mapRoute?.points ?? const [];
    if (points.isEmpty) {
      return Card(
        key: const Key('trip_route_unavailable_card'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(
                Icons.map_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                'Route unavailable',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'No GPS route points were recorded for this trip.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final detail = widget.detail;
    final polyline = points
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();
    final markers = buildTripDetailMarkers(detail, polyline);

    final fitSignature = '${detail.tripId}:${polyline.length}';
    if (_fittedTripKey != fitSignature) {
      _fittedTripKey = fitSignature;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.mapController.fitBounds(polyline);
      });
    }

    final bounds = widget.mapRoute?.bounds;
    final initialCenter = bounds != null
        ? LatLng(bounds.centerLat, bounds.centerLng)
        : polyline.first;

    return SizedBox(
      height: 300,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AppMap(
          key: const Key('trip_detail_map'),
          center: initialCenter,
          zoom: 14.0,
          polyline: polyline,
          markers: markers,
          controller: widget.mapController,
        ),
      ),
    );
  }
}
