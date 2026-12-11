import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_osrm_navigation/flutter_osrm_navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'support/drive.dart';

/// An app with large, bold text, as the accessibility settings give.
Widget app(Widget child, {double textScale = 1.3, bool bold = true}) =>
    MaterialApp(
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale), boldText: bold),
        child: page!,
      ),
      home: Scaffold(body: child),
    );

void setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const banner = ValueKey('nav-banner');
const etaBar = ValueKey('nav-eta-bar');
const street = ValueKey('nav-street');
const chip = ValueKey('nav-then-chip');

/// Long Greek street names, with a turn right after the first one.
NavRoute greekRoute() => navRoute(trackStart, [
  (90, 600, 'Λεωφόρος Βασιλέως Κωνσταντίνου'),
  (0, 100, 'Αγίας Γλυκερίας'),
  (90, 400, 'Παναγιώτη Κανελλόπουλου'),
]);

List<LatLng> greekPath() => legs(trackStart, [(90, 600), (0, 100), (90, 400)]);

IconButton stopButton(Drive d) => IconButton(
  key: const ValueKey('stop'),
  icon: const Icon(Icons.close),
  onPressed: d.nav.stop,
);

void main() {
  group('compact layout on a short map', () {
    const screen = Size(576, 350);

    testWidgets('576x350, text 1.3 and bold, long Greek: the card and the '
        'bar fit, the speed and the button sit above the bar', (tester) async {
      setScreen(tester, screen);
      final d = Drive(strings: const GreekNavigationStrings());
      d.start(greekRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            bannerLayout: NavigationBannerLayout.compact,
            bannerActions: [stopButton(d)],
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(greekPath()).take(3)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);

      // The card: top start, half the map wide, the street and not the
      // whole sentence.
      final card = tester.getRect(find.byKey(banner));
      expect(card.left, 12);
      expect(card.top, 8);
      expect(card.width, 288);
      expect(card.height, lessThan(screen.height * 0.32));
      expect(tester.widget<Text>(find.byKey(street)).data, 'Αγίας Γλυκερίας');
      expect(tester.widget<Text>(find.byKey(street)).maxLines, 2);
      expect(find.textContaining('Στρίψτε'), findsNothing);
      expect(find.byIcon(Icons.turn_left), findsOneWidget);
      expect(tester.getSize(find.byIcon(Icons.turn_left)).width, 44);
      expect(find.byKey(const ValueKey('nav-distance')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-then')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(banner),
          matching: find.byKey(const ValueKey('nav-eta')),
        ),
        findsNothing,
      );

      // The bar: one line along the bottom, with the stop button.
      final bar = tester.getRect(find.byKey(etaBar));
      expect(bar.height, 44);
      expect(bar.left, 12);
      expect(bar.right, screen.width - 12);
      expect(bar.bottom, screen.height - 8);
      final eta = tester.getRect(find.byKey(const ValueKey('nav-eta')));
      expect(bar.contains(eta.topLeft), isTrue);
      expect(bar.contains(eta.bottomRight), isTrue);
      expect(
        find.descendant(
          of: find.byKey(etaBar),
          matching: find.byKey(const ValueKey('stop')),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('λεπ.'), findsOneWidget);

      // The voice button left the card for the top end of the map.
      expect(
        find.descendant(
          of: find.byKey(banner),
          matching: find.byType(IconButton),
        ),
        findsNothing,
      );
      final voice = tester.getRect(find.byKey(const ValueKey('nav-voice')));
      expect(voice.right, screen.width - 12);
      expect(voice.top, 8);
      expect(voice.overlaps(card), isFalse);
      await tester.tap(find.byKey(const ValueKey('nav-voice')));
      await tester.pump();
      expect(d.nav.voiceEnabled, isFalse);
      expect(find.byIcon(Icons.volume_off), findsOneWidget);

      // The speed and the re-center button above the bar, apart.
      final speed = tester.getRect(find.byKey(const ValueKey('nav-speed')));
      expect(speed.bottom, lessThanOrEqualTo(bar.top - 8));
      expect(speed.top, greaterThan(card.bottom));
      await tester.dragFrom(const Offset(400, 200), const Offset(0, 60));
      await tester.pump();
      final recenter = tester.getRect(
        find.byKey(const ValueKey('nav-recenter')),
      );
      expect(recenter.bottom, lessThanOrEqualTo(bar.top - 8));
      expect(recenter.overlaps(speed), isFalse);
      expect(recenter.overlaps(card), isFalse);
      expect(recenter.overlaps(voice), isFalse);
      expect(recenter.width, recenter.height, reason: 'round, no label');
      expect(
        tester
            .widget<FloatingActionButton>(
              find.byKey(const ValueKey('nav-recenter')),
            )
            .tooltip,
        'Επανακέντρωση',
      );
      expect(tester.takeException(), isNull);

      // Close to the turn the one right after shows as a chip under the
      // card, the word and the icon only.
      await tester.runAsync(() => d.feed(drive(greekPath()).skip(3).take(52)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(chip), findsOneWidget);
      final then = tester.getRect(find.byKey(chip));
      final cardNow = tester.getRect(find.byKey(banner));
      expect(then.top, greaterThanOrEqualTo(cardNow.bottom));
      expect(then.left, cardNow.left);
      expect(then.width, lessThan(cardNow.width / 2));
      expect(then.bottom, lessThan(screen.height * 0.5));
      expect(
        find.descendant(of: find.byKey(chip), matching: find.text('Μετά')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(chip),
          matching: find.byIcon(Icons.turn_right),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Κανελλόπουλου'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('stop')));
      await tester.pump();
      expect(find.byKey(banner), findsNothing);
      expect(find.byKey(etaBar), findsNothing);
      expect(find.byKey(const ValueKey('nav-voice')), findsNothing);
    });

    testWidgets('recalculating, off the route, weak GPS and arrived fit '
        'the card', (tester) async {
      setScreen(tester, screen);
      final d = Drive(strings: const GreekNavigationStrings())..hold = true;
      d.start(greekRoute(), name: 'Αγίας Γλυκερίας 12');
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            bannerLayout: NavigationBannerLayout.compact,
            bannerActions: [stopButton(d)],
          ),
        ),
      );
      double cardHeight() => tester.getSize(find.byKey(banner)).height;

      // Off the line to the south.
      await tester.runAsync(
        () => d.feed(
          drive(legs(offsetBy(trackStart, 90, 50), [(180, 100)])).take(8),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('nav-recalculating')), findsOneWidget);
      expect(find.text('Επανυπολογισμός…'), findsOneWidget);
      expect(cardHeight(), lessThan(60));
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => d.complete(null));
      await tester.pump();
      expect(find.byKey(const ValueKey('nav-off-route')), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(d.nav.strings.offRoute)).maxLines,
        1,
      );
      expect(cardHeight(), lessThan(screen.height * 0.42));
      expect(tester.takeException(), isNull);

      // Fixes too rough to use.
      await tester.runAsync(
        () => d.feed([
          for (var i = 0; i < 12; i++)
            SimFix(offsetBy(trackStart, 90, 60), accuracy: 900),
        ]),
      );
      await tester.pump();
      if (d.nav.gpsSignal != GpsSignal.good) {
        expect(find.byKey(const ValueKey('nav-gps')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      d.hold = false;
      d.nav.start(greekRoute());
      await tester.runAsync(() => d.feed(drive(greekPath())));
      await tester.pump();
      expect(find.byKey(const ValueKey('nav-arrived')), findsOneWidget);
      expect(find.text('Φτάσατε στον προορισμό'), findsOneWidget);
      expect(cardHeight(), lessThan(80));
      // Nothing left to say in the bar: the stop button alone, at the end.
      expect(find.byKey(const ValueKey('nav-eta')), findsNothing);
      final bar = tester.getRect(find.byKey(etaBar));
      expect(bar.width, lessThan(80));
      expect(bar.right, screen.width - 12);
      expect(bar.bottom, screen.height - 8);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('stop')));
      await tester.pump();
      expect(d.nav.isActive, isFalse);
    });

    testWidgets('the card is never under 280 wide, and stays clear of the '
        'voice button on a narrow map', (tester) async {
      setScreen(tester, const Size(320, 350));
      final d = Drive(strings: const GreekNavigationStrings());
      d.start(greekRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            bannerLayout: NavigationBannerLayout.compact,
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(greekPath()).take(3)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byKey(banner));
      final voice = tester.getRect(find.byKey(const ValueKey('nav-voice')));
      expect(card.right, lessThanOrEqualTo(voice.left - 8));
      expect(voice.right, 320 - 12);

      // Room for it: 280, though half the map is less.
      setScreen(tester, const Size(400, 350));
      await tester.pump();
      expect(tester.getSize(find.byKey(banner)).width, 280);
      // And no wider than bannerMaxWidth on a wide one.
      setScreen(tester, const Size(1400, 350));
      await tester.pump();
      expect(tester.getSize(find.byKey(banner)).width, 560);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the voice button asks for a tap or says there is no voice', (
      tester,
    ) async {
      setScreen(tester, screen);
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            bannerLayout: NavigationBannerLayout.compact,
          ),
        ),
      );
      await tester.pump();
      FloatingActionButton button(String key) =>
          tester.widget<FloatingActionButton>(find.byKey(ValueKey(key)));
      expect(button('nav-voice').tooltip, 'Mute voice');

      d.voice.current = VoiceState.needsTap;
      d.nav.voiceEnabled = false;
      d.nav.voiceEnabled = true;
      await tester.pump();
      expect(
        button('nav-voice-tap').tooltip,
        const EnglishNavigationStrings().voiceTapHint,
      );
      expect(button('nav-voice-tap').onPressed, isNotNull);

      d.voice.current = VoiceState.unavailable;
      d.nav.voiceEnabled = false;
      await tester.pump();
      expect(
        button('nav-voice-none').tooltip,
        'No voice directions on this device',
      );
      expect(button('nav-voice-none').onPressed, isNull);
    });
  });

  group('NavigationBannerLayout.auto', () {
    Future<Drive> pump(WidgetTester tester, Size size) async {
      setScreen(tester, size);
      final d = Drive(strings: const GreekNavigationStrings());
      d.start(greekRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(
            controller: d.nav,
            initialCenter: trackStart,
            bannerLayout: NavigationBannerLayout.auto,
            bannerActions: [stopButton(d)],
          ),
        ),
      );
      await tester.runAsync(() => d.feed(drive(greekPath()).take(3)));
      await tester.pump();
      return d;
    }

    testWidgets('a 360x640 portrait map stays on the full banner', (
      tester,
    ) async {
      await pump(tester, const Size(360, 640));
      expect(tester.takeException(), isNull);
      expect(find.byKey(street), findsNothing);
      expect(find.byKey(etaBar), findsNothing);
      expect(find.byKey(const ValueKey('nav-instruction')), findsOneWidget);
      expect(
        find.text('Στρίψτε αριστερά στην Αγίας Γλυκερίας'),
        findsOneWidget,
      );
      final card = tester.getRect(find.byKey(banner));
      expect(card.width, 360 - 24, reason: 'across the top');
      expect(
        find.descendant(
          of: find.byKey(banner),
          matching: find.byKey(const ValueKey('nav-eta')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(banner),
          matching: find.byKey(const ValueKey('nav-voice')),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget(find.byKey(const ValueKey('nav-voice'))),
        isA<IconButton>(),
      );
    });

    testWidgets('a short map goes compact, and back when it grows', (
      tester,
    ) async {
      await pump(tester, const Size(576, 350));
      expect(tester.takeException(), isNull);
      expect(find.byKey(street), findsOneWidget);
      expect(find.byKey(etaBar), findsOneWidget);
      expect(tester.getSize(find.byKey(banner)).width, 288);
      final state = tester.state(find.byType(FlutterMap));

      // Just under and just at the height where it switches.
      setScreen(tester, const Size(576, 419));
      await tester.pump();
      expect(find.byKey(etaBar), findsOneWidget);
      setScreen(tester, const Size(576, 420));
      await tester.pump();
      expect(find.byKey(etaBar), findsNothing);
      expect(find.byKey(const ValueKey('nav-instruction')), findsOneWidget);
      expect(tester.state(find.byType(FlutterMap)), same(state));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the height that counts is the map\'s, not the screen\'s', (
      tester,
    ) async {
      setScreen(tester, const Size(800, 900));
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          Column(
            children: [
              SizedBox(
                height: 300,
                child: NavigationMap(
                  controller: d.nav,
                  initialCenter: trackStart,
                  bannerLayout: NavigationBannerLayout.auto,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(etaBar), findsOneWidget);
      expect(tester.getRect(find.byKey(etaBar)).bottom, 300 - 8);
    });

    testWidgets('full is the default and does not look at the size', (
      tester,
    ) async {
      setScreen(tester, const Size(576, 350));
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          NavigationMap(controller: d.nav, initialCenter: trackStart),
          textScale: 1,
          bold: false,
        ),
      );
      await tester.pump();
      expect(find.byKey(etaBar), findsNothing);
      expect(find.byKey(street), findsNothing);
      expect(find.byKey(const ValueKey('nav-instruction')), findsOneWidget);
      expect(
        tester.widget<NavigationMap>(find.byType(NavigationMap)).bannerLayout,
        NavigationBannerLayout.full,
      );
    });
  });

  group('NavigationBanner compact', () {
    Widget boxed(Widget child) => app(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 288, child: child),
      ),
    );

    testWidgets('the street, the ref, or the instruction when there is '
        'neither', (tester) async {
      final d = Drive(strings: const GreekNavigationStrings());
      NavStep step(String type, {String name = '', String ref = ''}) => NavStep(
        maneuverType: type,
        modifier: type == 'turn' ? 'left' : null,
        location: offsetBy(trackStart, 90, 600),
        distanceM: 500,
        durationS: 50,
        streetName: name,
        ref: ref,
      );
      NavRoute route(NavStep turn) {
        final r = testRoute();
        return NavRoute(
          points: r.points,
          steps: [r.steps.first, turn, ...r.steps.skip(2)],
          distanceM: r.distanceM,
          durationS: r.durationS,
        );
      }

      await tester.pumpWidget(
        boxed(NavigationBanner(controller: d.nav, compact: true)),
      );
      expect(find.byKey(banner), findsNothing, reason: 'not navigating');

      String shown() => tester.widget<Text>(find.byKey(street)).data!;
      d.start(route(step('turn', name: 'Αγίας Γλυκερίας', ref: 'ΕΟ2')));
      await tester.pump();
      expect(shown(), 'Αγίας Γλυκερίας');
      d.nav.start(route(step('turn', ref: 'ΕΟ2')));
      await tester.pump();
      expect(shown(), 'ΕΟ2');
      d.nav.start(route(step('turn')));
      await tester.pump();
      expect(shown(), 'Στρίψτε αριστερά');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a roundabout keeps its exit, an arrival its words', (
      tester,
    ) async {
      final d = Drive();
      final r = testRoute();
      d.start(
        NavRoute(
          points: r.points,
          steps: [
            r.steps.first,
            NavStep(
              maneuverType: 'roundabout',
              location: offsetBy(trackStart, 90, 600),
              distanceM: 500,
              durationS: 50,
              streetName: 'Agias Sofias',
              exit: 2,
            ),
            ...r.steps.skip(2),
          ],
          distanceM: r.distanceM,
          durationS: r.durationS,
        ),
      );
      await tester.pumpWidget(
        boxed(NavigationBanner(controller: d.nav, compact: true)),
      );
      expect(
        tester.widget<Text>(find.byKey(street)).data,
        '2nd · Agias Sofias',
      );

      d.nav.start(
        navRoute(
          trackStart,
          [(90, 600, 'Egnatia'), (0, 500, 'Agias Sofias')],
          stopsAfter: {0},
        ),
      );
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(street)).data,
        'Arrive at the stop',
      );
      expect(find.byIcon(Icons.place), findsOneWidget);
    });

    testWidgets('showThen false leaves the chip out, showFooter puts the '
        'time left under the card', (tester) async {
      final d = Drive()..hold = true;
      d.start(
        navRoute(trackStart, [
          (90, 600, 'Egnatia'),
          (0, 100, 'Agias Sofias'),
          (90, 400, 'Ermou'),
        ]),
      );
      Widget card({bool then = true, bool footer = true}) => boxed(
        NavigationBanner(
          controller: d.nav,
          compact: true,
          showThen: then,
          showFooter: footer,
          footerActions: [stopButton(d)],
        ),
      );
      await tester.pumpWidget(card());
      await tester.runAsync(
        () => d.feed(
          drive(legs(trackStart, [(90, 600), (0, 100), (90, 400)])).take(55),
        ),
      );
      await tester.pump();
      expect(find.byKey(chip), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-eta')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-actions-top')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(card(then: false, footer: false));
      expect(find.byKey(chip), findsNothing);
      expect(find.byKey(const ValueKey('nav-eta')), findsNothing);
      // No footer for them: the buttons come up into the card.
      expect(find.byKey(const ValueKey('nav-actions-top')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the full banner takes showThen too', (tester) async {
      final d = Drive()..hold = true;
      d.start(
        navRoute(trackStart, [
          (90, 600, 'Egnatia'),
          (0, 100, 'Agias Sofias'),
          (90, 400, 'Ermou'),
        ]),
      );
      await tester.pumpWidget(app(NavigationBanner(controller: d.nav)));
      await tester.runAsync(
        () => d.feed(
          drive(legs(trackStart, [(90, 600), (0, 100), (90, 400)])).take(55),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('nav-then')), findsOneWidget);
      await tester.pumpWidget(
        app(NavigationBanner(controller: d.nav, showThen: false)),
      );
      expect(find.byKey(const ValueKey('nav-then')), findsNothing);
    });
  });

  group('NavigationEtaBar', () {
    testWidgets('one line of 44 with the time, the distance and the '
        'arrival, nothing when not navigating', (tester) async {
      setScreen(tester, const Size(576, 350));
      final d = Drive(strings: const GreekNavigationStrings());
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.bottomCenter,
            child: NavigationEtaBar(
              controller: d.nav,
              actions: [stopButton(d)],
            ),
          ),
        ),
      );
      expect(find.byKey(etaBar), findsNothing);
      expect(NavigationEtaBar.showsFor(d.nav, hasActions: true), isFalse);

      d.start(greekRoute());
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(NavigationEtaBar.showsFor(d.nav), isTrue);
      final bar = tester.getRect(find.byKey(etaBar));
      expect(bar.height, 44);
      expect(bar.width, 576);
      final text = tester.widget<Text>(find.byKey(const ValueKey('nav-eta')));
      expect(text.maxLines, 1);
      final line = text.textSpan!.toPlainText();
      expect(line, contains('2 λεπ.'));
      expect(line, contains('1,1 χλμ'));
      expect(line, contains('άφιξη'));
      await tester.tap(find.byKey(const ValueKey('stop')));
      await tester.pump();
      expect(find.byKey(etaBar), findsNothing);
    });

    testWidgets('fits a narrow place with large text', (tester) async {
      final d = Drive(strings: const GreekNavigationStrings());
      d.start(greekRoute());
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: NavigationEtaBar(
                controller: d.nav,
                height: 40,
                actions: [stopButton(d)],
              ),
            ),
          ),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(etaBar)), const Size(200, 40));
    });

    testWidgets('next to the full banner without its footer', (tester) async {
      final d = Drive();
      d.start(testRoute());
      await tester.pumpWidget(
        app(
          Column(
            children: [
              NavigationBanner(controller: d.nav, showFooter: false),
              NavigationEtaBar(controller: d.nav),
            ],
          ),
          textScale: 1,
          bold: false,
        ),
      );
      expect(find.byKey(const ValueKey('nav-eta')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(etaBar),
          matching: find.byKey(const ValueKey('nav-eta')),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('3 min'), findsOneWidget);
    });
  });
}
