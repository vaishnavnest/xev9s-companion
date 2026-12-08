import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Minimum and maximum zoom bounds enforced by [AppMap].
const double appMapMinZoom = 3.0;
const double appMapMaxZoom = 18.0;

/// Animates [mapController] smoothly to [target] and optional [zoom] using
/// [animController]. Returns the attached listener so the caller can cancel it
/// on subsequent animations or disposal.
VoidCallback animateMapCamera({
  required MapController mapController,
  required AnimationController animController,
  required LatLng target,
  required void Function(VoidCallback listener) onClearListener,
  double? zoom,
}) {
  final currentZoom = mapController.camera.zoom;
  final targetZoom = (zoom ?? currentZoom).clamp(appMapMinZoom, appMapMaxZoom);
  final latTween = LatLngTween(begin: mapController.camera.center, end: target);
  final zoomTween = Tween<double>(begin: currentZoom, end: targetZoom);
  final animation = CurvedAnimation(
    parent: animController,
    curve: Curves.fastOutSlowIn,
  );

  void listener() {
    mapController.move(
      latTween.evaluate(animation),
      zoomTween.evaluate(animation),
    );
  }

  animController.reset();
  animController.addListener(listener);
  animController.forward().whenComplete(() => onClearListener(listener));
  return listener;
}

/// Fits [mapController] to show all [points] within [padding], or centers on a
/// single point when all points are identical.
void fitMapCameraBounds({
  required MapController mapController,
  required List<LatLng> points,
  required EdgeInsets padding,
  required void Function(LatLng target, {double? zoom}) onSinglePoint,
}) {
  final validPoints = points
      .where(
        (p) =>
            p.latitude.isFinite &&
            p.longitude.isFinite &&
            p.latitude >= -85.05112878 &&
            p.latitude <= 85.05112878 &&
            p.longitude >= -180.0 &&
            p.longitude <= 180.0,
      )
      .toList(growable: false);
  if (validPoints.isEmpty) return;

  final first = validPoints.first;
  final allIdentical = validPoints.every(
    (p) => p.latitude == first.latitude && p.longitude == first.longitude,
  );
  if (validPoints.length == 1 || allIdentical) {
    onSinglePoint(first, zoom: 15.0);
    return;
  }

  try {
    final bounds = LatLngBounds.fromPoints(validPoints);
    final size = mapController.camera.nonRotatedSize;
    if (size.width <= padding.horizontal || size.height <= padding.vertical) {
      onSinglePoint(bounds.center, zoom: 14.0);
      return;
    }
    mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: padding,
        maxZoom: 16.5,
        minZoom: appMapMinZoom,
      ),
    );
  } catch (_) {
    // Fallback if map camera is not yet laid out.
  }
}
