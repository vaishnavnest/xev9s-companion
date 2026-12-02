import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/app_map.dart';
import '../../domain/trip_detail.dart';
import '../trips_view_model.dart';

/// Builds start, ongoing-vehicle, and end [AppMapMarker] pins for a trip route.
List<AppMapMarker> buildTripDetailMarkers(
  TripDetail detail,
  List<LatLng> polyline,
) {
  final startLabel =
      'Start: ${TripsViewModel.locationLabel(detail.startLocation)}';
  final startPoint = detail.startLocation.hasCoordinates
      ? LatLng(detail.startLocation.latitude!, detail.startLocation.longitude!)
      : polyline.first;

  final markers = <AppMapMarker>[
    AppMapMarker(
      point: startPoint,
      title: startLabel,
      child: _TripMarkerPin(
        markerKey: const Key('trip_start_marker'),
        tooltip: startLabel,
        color: Colors.green.shade700,
        icon: Icons.play_arrow_rounded,
        iconSize: 20,
      ),
    ),
  ];

  if (detail.isOngoing) {
    markers.add(
      AppMapMarker(
        point: polyline.last,
        isLive: false,
        title: 'Vehicle now',
        child: _TripMarkerPin(
          markerKey: const Key('trip_ongoing_end_marker'),
          tooltip: 'Vehicle now',
          color: Colors.grey.shade600,
          icon: Icons.directions_car_rounded,
          iconSize: 18,
        ),
      ),
    );
  } else if (detail.endLocation != null && detail.endLocation!.hasCoordinates) {
    final endLabel = 'End: ${TripsViewModel.locationLabel(detail.endLocation)}';
    markers.add(
      AppMapMarker(
        point: LatLng(
          detail.endLocation!.latitude!,
          detail.endLocation!.longitude!,
        ),
        title: endLabel,
        child: _TripMarkerPin(
          markerKey: const Key('trip_end_marker'),
          tooltip: endLabel,
          color: Colors.red.shade700,
          icon: Icons.flag_rounded,
          iconSize: 18,
        ),
      ),
    );
  } else if (polyline.length > 1) {
    markers.add(
      AppMapMarker(
        point: polyline.last,
        title: 'End',
        child: _TripMarkerPin(
          markerKey: const Key('trip_end_marker'),
          tooltip: 'End',
          color: Colors.red.shade700,
          icon: Icons.flag_rounded,
          iconSize: 18,
        ),
      ),
    );
  }

  return markers;
}

class _TripMarkerPin extends StatelessWidget {
  const _TripMarkerPin({
    required this.markerKey,
    required this.tooltip,
    required this.color,
    required this.icon,
    required this.iconSize,
  });

  final Key markerKey;
  final String tooltip;
  final Color color;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        key: markerKey,
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(icon, color: Colors.white, size: iconSize),
      ),
    );
  }
}
