import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_map_camera.dart';
import 'app_map_controller.dart';
import 'app_map_controls.dart';
import 'app_map_markers.dart';

export 'app_map_controller.dart';

/// Reusable map component wrapping [FlutterMap] with OpenStreetMap tiles,
/// camera auto-follow logic, on-screen controls, and accessibility semantics.
class AppMap extends ConsumerStatefulWidget {
  const AppMap({
    super.key,
    required this.center,
    this.zoom = 15.0,
    this.markers = const [],
    this.polyline = const [],
    this.controller,
    this.interactive = true,
  });

  final LatLng center;
  final double zoom;
  final List<AppMapMarker> markers;
  final List<LatLng> polyline;
  final AppMapController? controller;
  final bool interactive;

  @override
  ConsumerState<AppMap> createState() => _AppMapState();
}

class _AppMapState extends ConsumerState<AppMap>
    with SingleTickerProviderStateMixin {
  late final MapController _mapController;
  late AppMapController _effectiveController;
  late final AnimationController _animController;
  VoidCallback? _activeAnimListener;
  bool _internalControllerCreated = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _bindController(widget.controller);
  }

  void _bindController(AppMapController? controller) {
    if (controller != null) {
      _effectiveController = controller;
      _internalControllerCreated = false;
    } else {
      _effectiveController = AppMapController();
      _internalControllerCreated = true;
    }
    _effectiveController.attach(
      onRecenter: (target) => _animateTo(target ?? widget.center),
      onZoomIn: () => _stepZoom(1.0),
      onZoomOut: () => _stepZoom(-1.0),
      onFitBounds: _handleFitBounds,
    );
  }

  @override
  void didUpdateWidget(covariant AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller?.detach();
      if (_internalControllerCreated) _effectiveController.dispose();
      _bindController(widget.controller);
    }

    if (widget.center != oldWidget.center &&
        _effectiveController.isAutoFollow) {
      _animateTo(widget.center);
    }
  }

  @override
  void dispose() {
    if (_activeAnimListener != null) {
      _animController.removeListener(_activeAnimListener!);
      _activeAnimListener = null;
    }
    _effectiveController.detach();
    if (_internalControllerCreated) _effectiveController.dispose();
    _animController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _animateTo(LatLng target, {double? zoom}) {
    if (!mounted) return;
    if (_activeAnimListener != null) {
      _animController.removeListener(_activeAnimListener!);
      _activeAnimListener = null;
    }
    _activeAnimListener = animateMapCamera(
      mapController: _mapController,
      animController: _animController,
      target: target,
      zoom: zoom,
      onClearListener: (listener) {
        if (_activeAnimListener == listener) {
          _animController.removeListener(listener);
          _activeAnimListener = null;
        }
      },
    );
  }

  void _stepZoom(double delta) {
    final next = (_mapController.camera.zoom + delta).clamp(
      appMapMinZoom,
      appMapMaxZoom,
    );
    _animateTo(_mapController.camera.center, zoom: next);
  }

  void _handleFitBounds(List<LatLng> points, EdgeInsets padding) {
    if (!mounted) return;
    fitMapCameraBounds(
      mapController: _mapController,
      points: points,
      padding: padding,
      onSinglePoint: _animateTo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tileProvider = ref.watch(mapTileProviderProvider);

    return Semantics(
      label: 'Map showing vehicle location',
      child: Stack(
        children: [
          AppMapCanvas(
            mapController: _mapController,
            center: widget.center,
            zoom: widget.zoom,
            interactive: widget.interactive,
            tileProvider: tileProvider,
            polyline: widget.polyline,
            markers: widget.markers,
            onUserPan: _effectiveController.onUserPan,
          ),
          const Positioned(bottom: 4, right: 4, child: AppMapAttribution()),
          if (widget.interactive)
            Positioned(
              right: 16,
              top: 16,
              child: AppMapControlsOverlay(
                controller: _effectiveController,
                recenterTarget: widget.center,
              ),
            ),
        ],
      ),
    );
  }
}
