import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Where a tilted map goes on the screen.
///
/// flutter_map has no camera pitch, so the tilt is a perspective drawing of
/// the flat map. The position's point on the screen (the [pivot]) stays put
/// and the map leans back around it. The far edge shrinks, so the map is
/// laid out in a [box] larger than the screen that still covers all of it
/// once leaned.
///
/// With `k = 1 / (distance * height)`, `c = cos(theta)`, `s = sin(theta)`
/// and every y measured from the pivot, the map's y that shows at a screen
/// y is `screenY / (c + k * s * screenY)`.
@immutable
class TiltGeometry {
  const TiltGeometry._(
    this.screen,
    this.degrees,
    this.pivot,
    this.box,
    this._k,
    this._c,
    this._s,
  );

  /// The geometry for a map of [screen] size leaned back by [degrees], with
  /// the pivot [pivotAt] of the height down from the top and the eye
  /// [distance] map heights away.
  ///
  /// [degrees] is cut to [maxDegrees], see there.
  factory TiltGeometry.of(
    Size screen, {
    required double degrees,
    required double pivotAt,
    required double distance,
  }) {
    final w = screen.width;
    final h = screen.height;
    final at = pivotAt.clamp(0.0, 1.0);
    final pivot = Offset(w / 2, h * at);
    final flat = !(w > 0 && h > 0) || !w.isFinite || !h.isFinite;
    final most = maxDegrees(pivotAt: at, distance: distance);
    final used = flat || !(degrees > 0) ? 0.0 : math.min(degrees, most);
    if (used == 0) {
      return TiltGeometry._(screen, 0, pivot, Offset.zero & screen, 0, 1, 0);
    }
    final theta = used * math.pi / 180;
    final k = 1 / (math.max(distance, _leastDistance) * h);
    final c = math.cos(theta);
    final s = math.sin(theta);
    final y0 = pivot.dy;
    // The map's y (from the pivot) that shows at a screen y (from the pivot).
    double mapY(double screenY) => screenY / (c + k * s * screenY);
    final top = mapY(-y0); // <= 0
    final bottom = mapY(h - y0); // >= 0
    // How much the far edge shrinks, so how much wider the map has to be.
    final widen = 1 - k * s * top; // >= 1
    final boxW = w * widen;
    return TiltGeometry._(
      screen,
      used,
      pivot,
      Rect.fromLTWH((w - boxW) / 2, y0 + top, boxW, bottom - top),
      k,
      c,
      s,
    );
  }

  /// The least `c - k * s * y0` allowed, the scale of the map at the
  /// screen's top edge. At 0 that edge would be the horizon and the map
  /// would have to be endless.
  static const double minScaleAtTop = 0.3;

  static const double _leastDistance = 0.1;

  /// The most tilt in degrees for a pivot [pivotAt] of the height down and
  /// the eye [distance] map heights away: the angle at which the top edge
  /// of the screen shows the map at [minScaleAtTop] of its size.
  static double maxDegrees({
    required double pivotAt,
    required double distance,
  }) {
    // c - a * s = r * cos(theta + phi), with a = k * y0.
    final a = pivotAt.clamp(0.0, 1.0) / math.max(distance, _leastDistance);
    final r = math.sqrt(1 + a * a);
    final theta = math.acos(minScaleAtTop / r) - math.atan(a);
    return math.max(0, theta * 180 / math.pi);
  }

  /// The size of the map on the screen.
  final Size screen;

  /// The tilt in use, after the cut to [maxDegrees].
  final double degrees;

  /// The point on the screen that stays put, where the position sits.
  final Offset pivot;

  /// Where the flat map is laid out, in screen coordinates. It sticks out
  /// of the screen at the top and the sides.
  final Rect box;

  final double _k;
  final double _c;
  final double _s;

  /// Whether there is no tilt: [box] is the screen and [matrix] does
  /// nothing.
  bool get isFlat => degrees == 0;

  /// The [pivot] in the [box]'s coordinates, the origin of [matrix].
  Offset get origin => pivot - box.topLeft;

  /// The [pivot] as a fraction of the [box]'s height from its top, where
  /// the camera has to keep the position.
  double get focus => box.height > 0 ? origin.dy / box.height : 0.5;

  /// The transform that leans the map, to apply around [origin].
  Matrix4 get matrix => Matrix4.identity()
    ..setEntry(3, 2, _k)
    ..rotateX(-degrees * math.pi / 180);

  /// How many times the area of the screen the [box] is, about how many
  /// times the tiles of a flat map.
  double get areaFactor {
    final area = screen.width * screen.height;
    return area > 0 ? box.width * box.height / area : 1;
  }

  /// Where a point of the [box] (in its own coordinates) shows on the
  /// screen. Null for a point behind the eye, which is never inside the
  /// box.
  Offset? toScreen(Offset boxPoint) {
    final p = boxPoint - origin;
    final w = 1 - _k * _s * p.dy;
    if (w < 1e-3) return null;
    return pivot + Offset(p.dx / w, p.dy * _c / w);
  }

  /// The point of the [box] (in its own coordinates) that shows at
  /// [screenPoint].
  Offset toBox(Offset screenPoint) {
    final p = screenPoint - pivot;
    final y = p.dy / (_c + _k * _s * p.dy);
    return origin + Offset(p.dx * (1 - _k * _s * y), y);
  }

  /// The point of the [box] that shows in the middle of the screen.
  Offset get middle => toBox(screen.center(Offset.zero));

  @override
  bool operator ==(Object other) =>
      other is TiltGeometry &&
      other.screen == screen &&
      other.degrees == degrees &&
      other.pivot == pivot &&
      other.box == box &&
      other._k == _k;

  @override
  int get hashCode => Object.hash(screen, degrees, pivot, box, _k);
}
