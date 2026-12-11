import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_osrm_navigation/flutter_osrm_navigation.dart';
import 'package:flutter_osrm_navigation/src/widgets/gps_ticker.dart';
import 'package:flutter_osrm_navigation/src/widgets/tilt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'support/drive.dart';

Widget app(Widget child) => MaterialApp(
  theme: ThemeData(colorSchemeSeed: Colors.indigo),
  home: Scaffold(body: child),
);

const tiltKey = ValueKey('nav-tilt');
const puckKey = ValueKey('nav-upright-position');

/// The tilt in use, read back from the transform: 0 while flat.
double tiltOf(WidgetTester tester) {
  final m = tester.widget<Transform>(find.byKey(tiltKey)).transform;
  // rotateX(-theta): the y axis keeps cos(theta) of its length.
  return math.acos(m.entry(1, 1).clamp(-1.0, 1.0)) * 180 / math.pi;
}

/// Where a place on the map shows on the screen, through whatever
/// transform the map is drawn with.
Offset onScreen(WidgetTester tester, LatLng point) {
  final camera = MapCamera.of(
    tester.element(find.byType(NavigationPositionLayer)),
  );
  final box = tester.renderObject<RenderBox>(find.byType(FlutterMap));
  return box.localToGlobal(camera.latLngToScreenOffset(point));
}

/// Where the position marker's place shows on the screen.
Offset carOnScreen(WidgetTester tester) => onScreen(
  tester,
  tester
      .widget<NavigationPositionLayer>(find.byType(NavigationPositionLayer))
      .position!,
);

void main() {
  group('TiltGeometry', () {
    const screen = Size(576, 350);
    TiltGeometry at(double degrees, {double pivotAt = 0.7, double d = 1.6}) =>
        TiltGeometry.of(
          screen,
          degrees: degrees,
          pivotAt: pivotAt,
          distance: d,
        );

    /// [p] of the box through the matrix around the origin, as the
    /// Transform widget draws it.
    Offset throughMatrix(TiltGeometry g, Offset p) =>
        g.box.topLeft +
        g.origin +
        MatrixUtils.transformPoint(g.matrix, p - g.origin);

    test('flat at 0: the box is the screen and nothing moves', () {
      final g = at(0);
      expect(g.isFlat, isTrue);
      expect(g.box, Offset.zero & screen);
      expect(g.matrix, Matrix4.identity());
      expect(g.focus, closeTo(0.7, 1e-9));
      expect(g.toScreen(const Offset(100, 40)), const Offset(100, 40));
      expect(g.toBox(const Offset(100, 40)), const Offset(100, 40));
      expect(g.areaFactor, 1);
    });

    test('the pivot stays put at every angle', () {
      for (final degrees in [5.0, 20.0, 30.0, 40.0, 45.0, 50.0]) {
        final g = at(degrees);
        expect(g.pivot, Offset(screen.width / 2, screen.height * 0.7));
        final shown = throughMatrix(g, g.origin);
        expect(shown.dx, closeTo(g.pivot.dx, 1e-6), reason: '$degrees');
        expect(shown.dy, closeTo(g.pivot.dy, 1e-6), reason: '$degrees');
        expect(g.toScreen(g.origin), g.pivot);
        expect(g.focus, closeTo(g.origin.dy / g.box.height, 1e-12));
      }
    });

    test('toScreen is the matrix, toBox is its way back', () {
      final g = at(40);
      for (final p in [
        Offset.zero,
        Offset(g.box.width, 0),
        Offset(g.box.width / 3, g.box.height / 2),
        Offset(g.box.width, g.box.height),
        Offset(12, g.box.height - 5),
      ]) {
        final shown = g.toScreen(p)!;
        final matrix = throughMatrix(g, p);
        expect(shown.dx, closeTo(matrix.dx, 1e-6));
        expect(shown.dy, closeTo(matrix.dy, 1e-6));
        final back = g.toBox(shown);
        expect(back.dx, closeTo(p.dx, 1e-6));
        expect(back.dy, closeTo(p.dy, 1e-6));
      }
    });

    test('the box covers the whole screen once leaned', () {
      for (final degrees in [10.0, 30.0, 40.0, 50.0]) {
        for (final pivotAt in [0.5, 0.7, 0.85]) {
          final g = at(degrees, pivotAt: pivotAt);
          final box = Offset.zero & g.box.size;
          for (final corner in [
            Offset.zero,
            Offset(screen.width, 0),
            Offset(0, screen.height),
            Offset(screen.width, screen.height),
            Offset(screen.width / 2, screen.height / 2),
          ]) {
            final p = g.toBox(corner);
            expect(
              box.inflate(1e-6).contains(p),
              isTrue,
              reason: '$degrees at $pivotAt: $corner is $p of $box',
            );
          }
          // The top corners of the screen are the top corners of the box,
          // nothing is laid out for no reason.
          final topLeft = g.toBox(Offset.zero);
          expect(topLeft.dx, closeTo(0, 1e-6));
          expect(topLeft.dy, closeTo(0, 1e-6));
          expect(
            g.toBox(Offset(0, screen.height)).dy,
            closeTo(g.box.height, 1e-6),
          );
        }
      }
    });

    test('the angle is cut before the top edge reaches the horizon', () {
      final most = TiltGeometry.maxDegrees(pivotAt: 0.7, distance: 1.6);
      expect(most, closeTo(50.4, 0.1));
      expect(at(40).degrees, 40, reason: 'under the cut, left as it is');
      for (final degrees in [51.0, 60.0, 89.0, 500.0]) {
        final g = at(degrees);
        expect(g.degrees, closeTo(most, 1e-9));
        expect(g.box.isFinite, isTrue);
        // The scale of the map at the screen's top edge.
        final theta = g.degrees * math.pi / 180;
        final k = 1 / (1.6 * screen.height);
        final scale = math.cos(theta) - k * math.sin(theta) * g.pivot.dy;
        expect(scale, closeTo(TiltGeometry.minScaleAtTop, 1e-9));
      }
      // A closer eye or a lower pivot is cut sooner.
      expect(
        TiltGeometry.maxDegrees(pivotAt: 0.7, distance: 1),
        lessThan(most),
      );
      expect(
        TiltGeometry.maxDegrees(pivotAt: 0.9, distance: 1.6),
        lessThan(most),
      );
      expect(at(-10).isFlat, isTrue);
      expect(
        TiltGeometry.of(
          Size.zero,
          degrees: 40,
          pivotAt: 0.7,
          distance: 1.6,
        ).isFlat,
        isTrue,
      );
    });

    test('the cost in tiles: the box against the screen', () {
      final g30 = at(30);
      expect(g30.box.width / screen.width, closeTo(1.34, 0.01));
      expect(g30.box.height / screen.height, closeTo(1.39, 0.01));
      expect(g30.areaFactor, closeTo(1.87, 0.01));
      final g40 = at(40);
      expect(g40.box.width / screen.width, closeTo(1.58, 0.01));
      expect(g40.box.height / screen.height, closeTo(1.78, 0.01));
      expect(g40.areaFactor, closeTo(2.82, 0.01));
      // The same for any size of map: it is all in map heights.
      final other = TiltGeometry.of(
        const Size(360, 640),
        degrees: 40,
        pivotAt: 0.7,
        distance: 1.6,
      );
      expect(other.areaFactor, closeTo(g40.areaFactor, 1e-9));
    });
  });

  group('NavigationMap tilt', () {
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('tilt 0 builds the tree it always did', (tester) async {
      final d = Drive();
      d.start(
        navRoute(
          trackStart,
          [(90, 600, 'A'), (0, 500, 'B'), (90, 400, 'C')],
          stopsAfter: {0},
        ),
      );
      await tester.pumpWidget(
        app(NavigationMap(controller: d.nav, initialCenter: trackStart)),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);

      expect(find.byKey(tiltKey), findsNothing);
      expect(find.byKey(puckKey), findsNothing);
      expect(find.byKey(const ValueKey('nav-tilt-fog')), findsNothing);
      // Straight under the map's own stack, no layout step in between.
      final above = <Type>[];
      tester.element(find.byType(FlutterMap)).visitAncestorElements((e) {
        if (e.widget is NavigationMap) return false;
        above.add(e.widget.runtimeType);
        return true;
      });
      expect(above, [GpsTicker, Positioned, Stack, SizedBox]);
      expect(
        tester.getRect(find.byType(FlutterMap)),
        tester.getRect(find.byType(NavigationMap)),
      );
      // The markers are layers of the map.
      expect(find.byType(NavigationStopsLayer), findsOneWidget);
      expect(
        tester
            .widget<NavigationPositionLayer>(
              find.byType(NavigationPositionLayer),
            )
            .showMarker,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationPositionLayer),
          matching: find.byType(MarkerLayer),
        ),
        findsOneWidget,
      );
      expect(find.byType(MarkerLayer), findsNWidgets(2));
    });

    testWidgets('leans the map around the position, which stays put', (
      tester,
    ) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(controller: d.nav, initialCenter: trackStart, tilt: 40),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(5)));
      await settle(tester);
      await settle(tester);

      final screen = tester.getSize(find.byType(NavigationMap));
      final pivot = Offset(screen.width / 2, screen.height * 0.7);
      expect(tiltOf(tester), closeTo(40, 1e-6));
      final g = TiltGeometry.of(
        screen,
        degrees: 40,
        pivotAt: 0.7,
        distance: 1.6,
      );
      // The map is laid out in the larger box.
      expect(
        tester.renderObject<RenderBox>(find.byType(FlutterMap)).size,
        g.box.size,
      );
      final car = carOnScreen(tester);
      expect((car - pivot).distance, lessThan(0.5));
      // The marker is drawn over the map, upright, on the same point.
      expect(
        (tester.getCenter(find.byKey(puckKey)) - pivot).distance,
        lessThan(0.5),
      );
      expect(
        find.ancestor(of: find.byKey(puckKey), matching: find.byKey(tiltKey)),
        findsNothing,
      );
      expect(
        tester
            .widget<NavigationPositionLayer>(
              find.byType(NavigationPositionLayer),
            )
            .showMarker,
        isFalse,
      );
      // More road ahead: a point 300 m on shows, higher than it would on
      // the flat map.
      final ahead = onScreen(tester, offsetBy(d.nav.displayPosition!, 90, 300));
      expect(ahead.dy, greaterThan(0));
      expect(ahead.dy, lessThan(pivot.dy));
      expect(find.byKey(const ValueKey('nav-tilt-fog')), findsOneWidget);
    });

    testWidgets('the position stays on the pivot when the map is resized', (
      tester,
    ) async {
      final d = Drive();
      d.start(testRoute());
      Widget sized(Size size) => app(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: size,
            child: NavigationMap(
              controller: d.nav,
              initialCenter: trackStart,
              tilt: 40,
            ),
          ),
        ),
      );
      await tester.pumpWidget(sized(const Size(576, 350)));
      await tester.runAsync(() => d.feed(drive(routePath()).take(5)));
      await settle(tester);
      expect(
        (carOnScreen(tester) - const Offset(288, 245)).distance,
        lessThan(0.5),
      );
      // No new fix: the camera is moved again after the frame.
      await tester.pumpWidget(sized(const Size(400, 500)));
      await tester.pump();
      expect(
        (carOnScreen(tester) - const Offset(200, 350)).distance,
        lessThan(0.5),
      );
      expect(
        (tester.getCenter(find.byKey(puckKey)) - const Offset(200, 350))
            .distance,
        lessThan(0.5),
      );
    });

    testWidgets('animates when navigation starts and when it ends, the '
        'position on the pivot in every frame', (tester) async {
      final d = Drive();
      await tester.pumpWidget(
        app(
          NavigationMap(controller: d.nav, initialCenter: trackStart, tilt: 40),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      final screen = tester.getSize(find.byType(NavigationMap));
      final pivot = Offset(screen.width / 2, screen.height * 0.7);

      // Not navigating: drawn through the tilt, at 0 degrees.
      expect(tiltOf(tester), 0);
      expect(find.byKey(const ValueKey('nav-tilt-fog')), findsNothing);
      expect(
        tester.renderObject<RenderBox>(find.byType(FlutterMap)).size,
        screen,
      );
      expect((carOnScreen(tester) - pivot).distance, lessThan(0.5));

      d.start(testRoute());
      await tester.pump();
      final seen = <double>[];
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        seen.add(tiltOf(tester));
        expect(
          (carOnScreen(tester) - pivot).distance,
          lessThan(0.5),
          reason: 'frame $i at ${seen.last} degrees',
        );
        expect(
          (tester.getCenter(find.byKey(puckKey)) - pivot).distance,
          lessThan(0.5),
          reason: 'the marker, frame $i',
        );
      }
      expect(seen.first, greaterThan(0));
      expect(seen.first, lessThan(10));
      expect(seen[4], greaterThan(10));
      expect(seen[4], lessThan(30));
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
      }
      expect(seen.last, closeTo(40, 1e-6), reason: 'there after 400 ms');

      // A fix on the way: the glide and the tilt at once.
      await settle(tester);
      d.nav.stop();
      await tester.runAsync(() => d.feed(drive(routePath()).skip(3).take(1)));
      await tester.pump();
      final back = <double>[];
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        back.add(tiltOf(tester));
        expect(
          (carOnScreen(tester) - pivot).distance,
          lessThan(0.5),
          reason: 'frame $i back at ${back.last} degrees',
        );
      }
      expect(back.first, lessThan(40));
      expect(back.first, greaterThan(30));
      for (var i = 1; i < back.length; i++) {
        expect(back[i], lessThanOrEqualTo(back[i - 1]));
      }
      expect(back.last, 0);
    });

    testWidgets('tiltOnlyWhileNavigating false tilts with no route, and '
        'no animations jumps', (tester) async {
      final d = Drive();
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 30,
            tiltOnlyWhileNavigating: false,
            tiltFog: false,
          ),
        ),
      );
      await tester.pump();
      expect(tiltOf(tester), closeTo(30, 1e-6));
      expect(find.byKey(const ValueKey('nav-tilt-fog')), findsNothing);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(800, 600),
            disableAnimations: true,
          ),
          child: app(
            NavigationMap(
              controller: d.nav,
              initialCenter: trackStart,
              tilt: 30,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tiltOf(tester), 0);
      d.start(testRoute());
      await tester.pump();
      expect(tiltOf(tester), closeTo(30, 1e-6));
    });

    testWidgets('a tilt past the horizon is cut', (tester) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(controller: d.nav, initialCenter: trackStart, tilt: 80),
        ),
      );
      await tester.pump();
      expect(
        tiltOf(tester),
        closeTo(TiltGeometry.maxDegrees(pivotAt: 0.7, distance: 1.6), 1e-6),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('stops, the destination and uprightMarkers are drawn on '
        'the projected point and take taps', (tester) async {
      final d = Drive();
      d.start(
        navRoute(trackStart, [(90, 200, 'A'), (0, 150, 'B')], stopsAfter: {0}),
      );
      final pin = offsetBy(trackStart, 60, 120);
      final flagged = offsetBy(trackStart, 100, 60);
      var taps = 0;
      var mapTaps = 0;
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            autoZoom: false,
            initialZoom: 17,
            onTap: (_, _) => mapTaps++,
            stopBuilder: (context, i, p) =>
                const SizedBox.expand(key: ValueKey('stop')),
            destinationBuilder: (context, p) =>
                const SizedBox.expand(key: ValueKey('end')),
            uprightMarkers: [
              UprightMarker(
                point: pin,
                width: 40,
                height: 40,
                onTap: () => taps++,
                child: const ColoredBox(
                  key: ValueKey('pin'),
                  color: Colors.red,
                ),
              ),
              UprightMarker(
                point: flagged,
                width: 20,
                height: 30,
                alignment: Alignment.topCenter,
                child: const SizedBox.expand(key: ValueKey('flagged')),
              ),
            ],
          ),
        ),
      );
      await tester.runAsync(
        () => d.feed(drive(legs(trackStart, [(90, 200)])).take(3)),
      );
      await settle(tester);
      await settle(tester);
      expect(tiltOf(tester), closeTo(40, 1e-6));

      // None of them inside the leaned map.
      for (final key in ['pin', 'flagged', 'stop', 'end']) {
        expect(
          find.ancestor(
            of: find.byKey(ValueKey(key)),
            matching: find.byKey(tiltKey),
          ),
          findsNothing,
          reason: key,
        );
      }
      expect(find.byType(NavigationStopsLayer), findsNothing);

      expect(
        (tester.getCenter(find.byKey(const ValueKey('pin'))) -
                onScreen(tester, pin))
            .distance,
        lessThan(0.5),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('pin'))),
        const Size(40, 40),
      );
      // topCenter: above the point, the middle of its bottom edge on it.
      final flag = tester.getRect(find.byKey(const ValueKey('flagged')));
      expect(flag.size, const Size(20, 30));
      expect(
        (flag.bottomCenter - onScreen(tester, flagged)).distance,
        lessThan(0.5),
      );
      final stops = d.nav.remainingWaypoints;
      expect(
        (tester.getCenter(find.byKey(const ValueKey('stop'))) -
                onScreen(tester, stops.single))
            .distance,
        lessThan(0.5),
      );
      expect(
        (tester.getCenter(find.byKey(const ValueKey('end'))) -
                onScreen(tester, d.nav.destination!))
            .distance,
        lessThan(0.5),
      );

      await tester.tap(find.byKey(const ValueKey('pin')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
      expect(mapTaps, 0, reason: 'the marker took it');

      // They follow the map when it is moved by hand.
      final before = tester.getCenter(find.byKey(const ValueKey('pin')));
      await tester.dragFrom(const Offset(400, 450), const Offset(-60, 40));
      await tester.pump();
      final after = tester.getCenter(find.byKey(const ValueKey('pin')));
      expect((after - before).distance, greaterThan(20));
      expect((after - onScreen(tester, pin)).distance, lessThan(0.5));
    });

    testWidgets('uprightMarkers on a flat map are a marker layer on top', (
      tester,
    ) async {
      final d = Drive();
      final pin = offsetBy(trackStart, 60, 120);
      var taps = 0;
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            initialZoom: 17,
            uprightMarkers: [
              UprightMarker(
                point: pin,
                onTap: () => taps++,
                child: const ColoredBox(
                  key: ValueKey('pin'),
                  color: Colors.red,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer).last);
      expect(layer.markers.single.point, pin);
      expect(layer.markers.single.rotate, isTrue);
      expect(
        (tester.getCenter(find.byKey(const ValueKey('pin'))) -
                onScreen(tester, pin))
            .distance,
        lessThan(0.5),
      );
      await tester.tap(find.byKey(const ValueKey('pin')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
    });

    testWidgets('a tap on the tilted map gives the place under the finger', (
      tester,
    ) async {
      final d = Drive();
      d.start(testRoute());
      LatLng? tapped;
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            onTap: (_, point) => tapped = point,
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      final place = offsetBy(d.nav.displayPosition!, 90, 150);
      final at = onScreen(tester, place);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tapped, isNotNull);
      expect(metresBetween(tapped!, place), lessThan(2));
    });

    testWidgets('a drag on the tilted map stops following, re-center '
        'brings the position back to the pivot', (tester) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(controller: d.nav, initialCenter: trackStart, tilt: 40),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      final screen = tester.getSize(find.byType(NavigationMap));
      final pivot = Offset(screen.width / 2, screen.height * 0.7);
      await tester.dragFrom(const Offset(400, 300), const Offset(0, 120));
      await tester.pump();
      expect(find.byKey(const ValueKey('nav-recenter')), findsOneWidget);
      expect((carOnScreen(tester) - pivot).distance, greaterThan(50));
      await tester.tap(find.byKey(const ValueKey('nav-recenter')));
      await settle(tester);
      await settle(tester);
      expect((carOnScreen(tester) - pivot).distance, lessThan(0.5));
    });

    testWidgets('moved by hand, what is under the pivot stays there while '
        'the tilt goes away', (tester) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            recenterAfter: Duration.zero,
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      final screen = tester.getSize(find.byType(NavigationMap));
      final pivot = Offset(screen.width / 2, screen.height * 0.7);
      await tester.dragFrom(const Offset(400, 300), const Offset(-80, 120));
      await tester.pump();
      final g = TiltGeometry.of(
        screen,
        degrees: 40,
        pivotAt: 0.7,
        distance: 1.6,
      );
      final under = MapCamera.of(
        tester.element(find.byType(NavigationPositionLayer)),
      ).screenOffsetToLatLng(g.origin);
      expect((onScreen(tester, under) - pivot).distance, lessThan(0.5));
      expect((carOnScreen(tester) - pivot).distance, greaterThan(50));

      d.nav.stop();
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(
          (onScreen(tester, under) - pivot).distance,
          lessThan(0.5),
          reason: 'frame $i at ${tiltOf(tester)} degrees',
        );
      }
      expect(tiltOf(tester), 0);
    });

    testWidgets('tilted and compact together on a short map', (tester) async {
      tester.view.physicalSize = const Size(576, 350);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final d = Drive(strings: const GreekNavigationStrings());
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            bannerLayout: NavigationBannerLayout.auto,
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('nav-eta-bar')), findsOneWidget);
      expect(tiltOf(tester), closeTo(40, 1e-6));
      expect(
        (carOnScreen(tester) - const Offset(288, 245)).distance,
        lessThan(0.5),
      );
      // The buttons over the map still take their taps.
      await tester.tap(find.byKey(const ValueKey('nav-voice')));
      await tester.pump();
      expect(d.nav.voiceEnabled, isFalse);
    });

    testWidgets('showPoint lands in the middle of what shows, also mid '
        'flight', (tester) async {
      final d = Drive();
      d.start(testRoute());
      final key = GlobalKey<NavigationMapState>();
      await tester.pumpWidget(
        app(
          NavigationMap(
            key: key,
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            recenterAfter: Duration.zero,
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      await settle(tester);
      final screen = tester.getSize(find.byType(NavigationMap));
      final middle = screen.center(Offset.zero);
      final camera = MapCamera.of(
        tester.element(find.byType(NavigationPositionLayer)),
      );
      final g = TiltGeometry.of(
        screen,
        degrees: 40,
        pivotAt: 0.7,
        distance: 1.6,
      );
      final wasInTheMiddle = camera.screenOffsetToLatLng(g.middle);
      expect(
        (onScreen(tester, wasInTheMiddle) - middle).distance,
        lessThan(0.5),
      );

      final there = offsetBy(trackStart, 0, 400);
      key.currentState!.showPoint(there);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      // Halfway through the flight (the ease is even around its middle):
      // the point halfway is in the middle of the screen.
      final halfway = LatLng(
        (wasInTheMiddle.latitude + there.latitude) / 2,
        (wasInTheMiddle.longitude + there.longitude) / 2,
      );
      expect((onScreen(tester, halfway) - middle).distance, lessThan(1));
      await tester.pump(const Duration(seconds: 1));
      expect(key.currentState!.following, isFalse);
      expect((onScreen(tester, there) - middle).distance, lessThan(0.5));
      // Not the middle of the map's box, which is off the screen's.
      final center = MapCamera.of(
        tester.element(find.byType(NavigationPositionLayer)),
      ).center;
      expect(metresBetween(center, there), greaterThan(10));
    });

    testWidgets('the tilt can be turned on and off without a new map', (
      tester,
    ) async {
      final d = Drive();
      d.start(testRoute());
      Widget map(double tilt) => app(
        NavigationMap(controller: d.nav, initialCenter: trackStart, tilt: tilt),
      );
      await tester.pumpWidget(map(0));
      await tester.runAsync(() => d.feed(drive(routePath()).take(3)));
      await settle(tester);
      final state = tester.state(find.byType(FlutterMap));
      final screen = tester.getSize(find.byType(NavigationMap));
      final pivot = Offset(screen.width / 2, screen.height * 0.7);
      final zoom = MapCamera.of(
        tester.element(find.byType(NavigationPositionLayer)),
      ).zoom;

      await tester.pumpWidget(map(35));
      await settle(tester);
      expect(tester.state(find.byType(FlutterMap)), same(state));
      expect(tiltOf(tester), closeTo(35, 1e-6));
      expect((carOnScreen(tester) - pivot).distance, lessThan(0.5));

      await tester.pumpWidget(map(0));
      await settle(tester);
      expect(tester.state(find.byType(FlutterMap)), same(state));
      expect(find.byKey(tiltKey), findsNothing);
      expect((carOnScreen(tester) - pivot).distance, lessThan(0.5));
      expect(
        MapCamera.of(tester.element(find.byType(NavigationPositionLayer))).zoom,
        closeTo(zoom, 0.01),
      );
    });

    testWidgets('the fog takes its color from the style', (tester) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            tilt: 40,
            style: const NavigationStyle(tiltFogColor: Color(0xFF102030)),
          ),
        ),
      );
      await tester.pump();
      final fog = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('nav-tilt-fog')),
      );
      final gradient = (fog.decoration as BoxDecoration).gradient!;
      expect(
        gradient.colors.first.withValues(alpha: 1),
        const Color(0xFF102030),
      );
      expect(gradient.colors.last.a, 0);
      expect(
        tester.getSize(find.byKey(const ValueKey('nav-tilt-fog'))).height,
        closeTo(tester.getSize(find.byType(NavigationMap)).height * 0.2, 1e-6),
      );

      final context = tester.element(find.byType(NavigationMap));
      expect(
        NavigationStyle.resolve(context).tiltFogColor,
        const Color(0xFFE8EEF3),
      );
      const a = NavigationStyle(tiltFogColor: Color(0xFF000000));
      const b = NavigationStyle(tiltFogColor: Color(0xFFFFFFFF));
      expect(a.merge(b).tiltFogColor, b.tiltFogColor);
      expect(a.merge(const NavigationStyle()).tiltFogColor, a.tiltFogColor);
      expect(a.copyWith().tiltFogColor, a.tiltFogColor);
      expect(a.lerp(b, 0.5).tiltFogColor, isNot(a.tiltFogColor));
    });

    testWidgets('a dark theme has a dark fog', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorSchemeSeed: Colors.indigo,
            brightness: Brightness.dark,
          ),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      expect(
        NavigationStyle.resolve(tester.element(find.byType(SizedBox)))
            .tiltFogColor,
        const Color(0xFF1E2328),
      );
    });
  });
}
