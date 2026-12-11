import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import 'style.dart';

/// The stops still ahead (numbered) and the destination last, each with
/// the widget to draw at it. Empty when not navigating.
///
/// Shared by the stops layer and the markers drawn over a tilted map.
List<({LatLng point, Widget child})> stopMarks(
  BuildContext context,
  NavigationController controller, {
  NavigationStyle? style,
  required double size,
  Widget Function(BuildContext context, int index, LatLng point)? stopBuilder,
  Widget Function(BuildContext context, LatLng point)? destinationBuilder,
}) {
  final destination = controller.destination;
  if (!controller.isActive || destination == null) return const [];
  final s = NavigationStyle.resolve(context, style);
  final stops = controller.remainingWaypoints;
  final first = controller.route == null
      ? 0
      : controller.route!.waypoints.length - stops.length;
  return [
    for (var i = 0; i < stops.length; i++)
      (
        point: stops[i],
        child:
            stopBuilder?.call(context, first + i, stops[i]) ??
            _Dot(
              color: s.stopColor,
              border: s.puckBorderColor,
              child: Text(
                '${first + i + 1}',
                style: TextStyle(
                  color: s.onMarkerColor,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.45,
                ),
              ),
            ),
      ),
    (
      point: destination,
      child:
          destinationBuilder?.call(context, destination) ??
          _Dot(
            color: s.destinationColor,
            border: s.puckBorderColor,
            child: Icon(Icons.flag, color: s.onMarkerColor, size: size * 0.55),
          ),
    ),
  ];
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.border, required this.child});

  final Color color;
  final Color border;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Center(child: child),
    );
  }
}
