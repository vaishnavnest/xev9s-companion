import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

export 'package:latlong2/latlong.dart' show LatLng;

/// Riverpod provider for injecting the map [TileProvider].
/// In production, defaults to [NetworkTileProvider]. In widget tests,
/// can be overridden with a no-network / fake tile provider.
final mapTileProviderProvider = Provider<TileProvider>((ref) {
  return NetworkTileProvider();
});

/// Pure logic controller managing auto-follow state, camera navigation,
/// and zoom levels for [AppMap].
class AppMapController extends ChangeNotifier {
  AppMapController({bool autoFollow = true}) : _isAutoFollow = autoFollow;

  bool _isAutoFollow;

  /// Whether the map automatically centers on position updates.
  /// Stops following once the user manually pans or drags the map.
  bool get isAutoFollow => _isAutoFollow;

  void Function(LatLng? target)? _recenterCallback;
  VoidCallback? _zoomInCallback;
  VoidCallback? _zoomOutCallback;
  void Function(List<LatLng> points, EdgeInsets padding)? _fitBoundsCallback;

  /// Invoked when a manual user pan gesture is detected on the map.
  void onUserPan() {
    if (_isAutoFollow) {
      _isAutoFollow = false;
      notifyListeners();
    }
  }

  /// Re-enables auto-follow mode and recenters the camera to [target].
  void recenter([LatLng? target]) {
    _isAutoFollow = true;
    notifyListeners();
    _recenterCallback?.call(target);
  }

  /// Fits the camera to show all [points] with sensible zoom limits.
  void fitBounds(
    List<LatLng> points, {
    EdgeInsets padding = const EdgeInsets.all(40),
  }) {
    _fitBoundsCallback?.call(points, padding);
  }

  /// Triggers a step zoom in on the map.
  void zoomIn() {
    _zoomInCallback?.call();
  }

  /// Triggers a step zoom out on the map.
  void zoomOut() {
    _zoomOutCallback?.call();
  }

  /// Internal attachment of active map handlers.
  void attach({
    required void Function(LatLng? target) onRecenter,
    required VoidCallback onZoomIn,
    required VoidCallback onZoomOut,
    void Function(List<LatLng> points, EdgeInsets padding)? onFitBounds,
  }) {
    _recenterCallback = onRecenter;
    _zoomInCallback = onZoomIn;
    _zoomOutCallback = onZoomOut;
    _fitBoundsCallback = onFitBounds;
  }

  /// Detaches active map handlers when unmounted.
  void detach() {
    _recenterCallback = null;
    _zoomInCallback = null;
    _zoomOutCallback = null;
    _fitBoundsCallback = null;
  }
}

/// Description of a marker to place on [AppMap].
class AppMapMarker {
  const AppMapMarker({
    required this.point,
    this.isLive = true,
    this.title,
    this.onTap,
    this.child,
  });

  /// Geographic coordinates of the marker.
  final LatLng point;

  /// Whether this marker represents live/connected telemetry.
  /// When false, rendered using a muted grey style to indicate offline/last-known.
  final bool isLive;

  /// Optional accessibility label or tooltip.
  final String? title;

  /// Optional tap callback.
  final VoidCallback? onTap;

  /// Optional custom marker widget override.
  final Widget? child;
}
