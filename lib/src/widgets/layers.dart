import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import 'stop_marks.dart';
import 'style.dart';

/// The route on a flutter_map: what is left of it, wide with an edge, and
/// the part already driven when [NavigationStyle.traveledColor] is set.
/// While off the route the line fades.
///
/// Put it in `FlutterMap.children` above the tiles.
class NavigationRouteLayer extends StatelessWidget {
  /// Creates the layer.
  const NavigationRouteLayer({
    super.key,
    required this.controller,
    this.style,
    this.progressMeters,
  });

  /// The navigation to draw.
  final NavigationController controller;

  /// Colors over the theme's.
  final NavigationStyle? style;

  /// Where along the route the line is cut, in metres. The controller's
  /// [NavigationController.progressMeters] when null. Set it when you
  /// animate the position, so the line ends right at the marker.
  final double? progressMeters;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isActive) return const SizedBox.shrink();
        final s = NavigationStyle.resolve(context, style);
        final line = controller.routeLine;
        final cut = progressMeters;
        final ahead = cut == null || line == null
            ? controller.remainingLine
            : line.remainingFrom(cut);
        final behind = s.traveledColor == null
            ? const <LatLng>[]
            : (cut == null || line == null
                  ? controller.traveledLine
                  : line.traveledTo(cut));
        return PolylineLayer(
          polylines: [
            if (behind.length >= 2)
              Polyline(
                points: behind,
                color: s.traveledColor!,
                strokeWidth: s.routeWidth * 0.75,
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
            if (ahead.length >= 2)
              Polyline(
                points: ahead,
                color: controller.offRoute ? s.offRouteLineColor : s.routeColor,
                strokeWidth: s.routeWidth,
                borderColor: s.routeBorderColor,
                borderStrokeWidth: s.routeBorderWidth,
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
          ],
        );
      },
    );
  }
}

/// The stops still ahead (numbered) and the destination, as markers.
class NavigationStopsLayer extends StatelessWidget {
  /// Creates the layer.
  const NavigationStopsLayer({
    super.key,
    required this.controller,
    this.style,
    this.size = 30,
    this.stopBuilder,
    this.destinationBuilder,
  });

  /// The navigation to draw.
  final NavigationController controller;

  /// Colors over the theme's.
  final NavigationStyle? style;

  /// Marker size.
  final double size;

  /// Your own widget for each stop. [index] is 0 for the first stop of the
  /// trip. Stop and destination markers stay upright when the map turns.
  final Widget Function(BuildContext context, int index, LatLng point)?
  stopBuilder;

  /// Your own widget for the destination.
  final Widget Function(BuildContext context, LatLng point)? destinationBuilder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final marks = stopMarks(
          context,
          controller,
          style: style,
          size: size,
          stopBuilder: stopBuilder,
          destinationBuilder: destinationBuilder,
        );
        if (marks.isEmpty) return const SizedBox.shrink();
        return MarkerLayer(
          markers: [
            for (final m in marks)
              Marker(
                point: m.point,
                // Upright on a map turned heading up.
                rotate: true,
                width: size,
                height: size,
                child: m.child,
              ),
          ],
        );
      },
    );
  }
}

/// A marker of your own that [NavigationMap] keeps upright: against the
/// turn of the map and, on a tilted map, against the tilt, which a marker
/// in a layer of the map leans with. See [NavigationMap.uprightMarkers].
@immutable
class UprightMarker {
  /// Creates a marker at [point].
  const UprightMarker({
    required this.point,
    required this.child,
    this.width = 30,
    this.height = 30,
    this.alignment = Alignment.center,
    this.onTap,
  });

  /// Where it is on the map.
  final LatLng point;

  /// What to draw.
  final Widget child;

  /// Width of [child].
  final double width;

  /// Height of [child].
  final double height;

  /// Where the marker sits around [point], as in flutter_map:
  /// [Alignment.center] puts its middle on the point,
  /// [Alignment.topCenter] puts it above the point with the middle of its
  /// bottom edge on it (a pin).
  final Alignment alignment;

  /// A tap on the marker. Without it touches go through to the map, unless
  /// [child] takes them itself.
  final VoidCallback? onTap;

  /// The [child], taking taps when [onTap] is set.
  Widget get tappable => onTap == null
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        );

  /// How far the top left corner of the marker is from its point.
  Offset get topLeft => Offset(
    -0.5 * width * (1 - alignment.x),
    -0.5 * height * (1 - alignment.y),
  );
}

/// The position marker: an arrow pointing the way of travel, or a dot when
/// the heading is not known, with the GPS accuracy circle when the position
/// is not drawn on the route.
///
/// [NavigationMap] uses it with a smooth glide between fixes. In your own
/// map, feed it from the controller:
///
/// ```dart
/// ListenableBuilder(
///   listenable: controller,
///   builder: (context, _) => NavigationPositionLayer(
///     position: controller.displayPosition,
///     heading: controller.displayHeading,
///   ),
/// )
/// ```
class NavigationPositionLayer extends StatelessWidget {
  /// Creates the layer.
  const NavigationPositionLayer({
    super.key,
    required this.position,
    this.heading,
    this.accuracyM,
    this.style,
    this.marker,
    this.showMarker = true,
  });

  /// Where to draw it. Nothing is drawn when null.
  final LatLng? position;

  /// Degrees from north. A dot when null.
  final double? heading;

  /// Radius of the accuracy circle in metres. None when null.
  final double? accuracyM;

  /// Colors over the theme's.
  final NavigationStyle? style;

  /// Your own marker instead of the arrow. It is turned to [heading], so
  /// draw it pointing up.
  final Widget? marker;

  /// Draw the marker. False leaves only the accuracy circle, for a marker
  /// drawn somewhere else (over a tilted map, say).
  final bool showMarker;

  /// The marker for [heading] turned by [turn] degrees more (the map's
  /// rotation, when it is drawn outside the map): [marker], or the arrow,
  /// or the dot when [heading] is null.
  static Widget markerFor(
    ResolvedNavigationStyle s, {
    double? heading,
    double turn = 0,
    Widget? marker,
  }) {
    final child =
        marker ??
        CustomPaint(
          size: Size.square(s.puckSize),
          painter: PuckPainter(
            color: s.puckColor,
            border: s.puckBorderColor,
            arrow: s.puckArrowColor,
            showArrow: heading != null,
          ),
        );
    return heading == null
        ? child
        : Transform.rotate(
            angle: (heading + turn) * math.pi / 180,
            child: child,
          );
  }

  @override
  Widget build(BuildContext context) {
    final p = position;
    if (p == null) return const SizedBox.shrink();
    final s = NavigationStyle.resolve(context, style);
    final h = heading;
    final acc = accuracyM;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (acc != null && acc > 5)
          CircleLayer(
            circles: [
              CircleMarker(
                point: p,
                radius: acc,
                useRadiusInMeter: true,
                color: s.accuracyColor,
                borderStrokeWidth: 0,
              ),
            ],
          ),
        if (showMarker)
          MarkerLayer(
            markers: [
              Marker(
                point: p,
                width: s.puckSize,
                height: s.puckSize,
                child: markerFor(s, heading: h, marker: marker),
              ),
            ],
          ),
      ],
    );
  }
}

/// Paints the default position marker, pointing up.
class PuckPainter extends CustomPainter {
  /// Creates the painter.
  const PuckPainter({
    required this.color,
    required this.border,
    required this.arrow,
    this.showArrow = true,
  });

  /// Fill.
  final Color color;

  /// Ring.
  final Color border;

  /// The arrow.
  final Color arrow;

  /// An arrow, or a plain dot.
  final bool showArrow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c.translate(0, 1.5),
      r - 1,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(c, r - 1, Paint()..color = border);
    canvas.drawCircle(c, r - 1 - r * 0.14, Paint()..color = color);
    if (!showArrow) return;
    final a = r * 0.52;
    final path = Path()
      ..moveTo(c.dx, c.dy - a)
      ..lineTo(c.dx + a * 0.78, c.dy + a * 0.8)
      ..lineTo(c.dx, c.dy + a * 0.38)
      ..lineTo(c.dx - a * 0.78, c.dy + a * 0.8)
      ..close();
    canvas.drawPath(path, Paint()..color = arrow);
  }

  @override
  bool shouldRepaint(PuckPainter old) =>
      old.color != color ||
      old.border != border ||
      old.arrow != arrow ||
      old.showArrow != showArrow;
}
