import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import 'app_map_camera.dart';
import 'app_map_controller.dart';

class _Epsg3857NoRepeat extends Epsg3857 {
  const _Epsg3857NoRepeat();

  @override
  bool get replicatesWorldLongitude => false;
}

/// Core [FlutterMap] canvas configured with OpenStreetMap tiles, optional
/// route polyline, and interactive/static markers.
class AppMapCanvas extends StatelessWidget {
  const AppMapCanvas({
    super.key,
    required this.mapController,
    required this.center,
    required this.zoom,
    required this.interactive,
    required this.tileProvider,
    required this.polyline,
    required this.markers,
    required this.onUserPan,
  });

  final MapController mapController;
  final LatLng center;
  final double zoom;
  final bool interactive;
  final TileProvider tileProvider;
  final List<LatLng> polyline;
  final List<AppMapMarker> markers;
  final VoidCallback onUserPan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        crs: const _Epsg3857NoRepeat(),
        initialCenter: LatLng(
          center.latitude.clamp(-85.05112878, 85.05112878),
          center.longitude.clamp(-180.0, 180.0),
        ),
        initialZoom: zoom.clamp(appMapMinZoom, appMapMaxZoom),
        minZoom: appMapMinZoom,
        maxZoom: appMapMaxZoom,
        cameraConstraint: CameraConstraint.contain(
          bounds: LatLngBounds(
            const LatLng(-85.05112878, -180.0),
            const LatLng(85.05112878, 180.0),
          ),
        ),
        interactionOptions: InteractionOptions(
          flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
        ),
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) onUserPan();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: AppConfig.mapTileUrl,
          userAgentPackageName: kIsWeb
              ? 'unknown'
              : AppConfig.mapUserAgentPackageName,
          tileProvider: tileProvider,
          evictErrorTileStrategy: EvictErrorTileStrategy.notVisible,
          errorTileCallback: (tile, error, _) {
            debugPrint(
              '[AppMap] Tile load failed (${tile.coordinates}): $error',
            );
          },
        ),
        if (polyline.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: polyline,
                strokeWidth: 4.0,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        if (markers.isNotEmpty)
          MarkerLayer(
            markers: markers.map((m) {
              return Marker(
                point: m.point,
                width: 44,
                height: 44,
                child: GestureDetector(
                  onTap: m.onTap,
                  child: AppMapDefaultMarker(marker: m),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}

/// Default visual marker rendered for an [AppMapMarker] when no custom
/// [AppMapMarker.child] is provided.
class AppMapDefaultMarker extends StatelessWidget {
  const AppMapDefaultMarker({super.key, required this.marker});

  final AppMapMarker marker;

  @override
  Widget build(BuildContext context) {
    if (marker.child != null) return marker.child!;

    final theme = Theme.of(context);
    if (marker.isLive) {
      return Tooltip(
        message: marker.title ?? 'Live vehicle position',
        child: Container(
          key: const ValueKey('live_marker'),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
            border: Border.all(color: Colors.white, width: 2.5),
          ),
          child: const Icon(
            Icons.navigation_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
      );
    }

    return Tooltip(
      message: marker.title ?? 'Last known position (offline)',
      child: Container(
        key: const ValueKey('offline_marker'),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.grey.shade600,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
          border: Border.all(color: Colors.white70, width: 2.5),
        ),
        child: const Icon(
          Icons.location_off_rounded,
          color: Colors.white,
          size: 22,
        ),
      ),
    );
  }
}

/// OpenStreetMap attribution badge overlaid at the bottom-right corner.
class AppMapAttribution extends StatelessWidget {
  const AppMapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        '© OpenStreetMap contributors',
        style: TextStyle(fontSize: 10, color: Colors.black87),
      ),
    );
  }
}
