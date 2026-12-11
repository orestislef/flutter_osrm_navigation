import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../route.dart';
import '../voice/voice.dart';
import '../events.dart';
import 'gps_ticker.dart';
import 'maneuver_icon.dart';
import 'style.dart';

/// How [NavigationMap] lays out the banner.
enum NavigationBannerLayout {
  /// [compact] when the map is shorter than
  /// [NavigationMap.compactBelowHeight] (a phone held sideways, a map that
  /// shares the screen with a panel), [full] otherwise.
  auto,

  /// One card across the top: the maneuver, the one right after it and a
  /// footer with the time and distance left.
  full,

  /// A small card at the top start with the maneuver, the voice button as
  /// a round map button at the top end, and the time and distance left in
  /// a [NavigationEtaBar] along the bottom. Leaves most of a short map
  /// free.
  compact,
}

/// The banner over the map while navigating.
///
/// The next maneuver (its icon, how far, the instruction) on a strong
/// color, the maneuver right after it when it comes close, a line while off
/// the route, and a footer with the time and distance left and the arrival
/// time. While a new route is on its way it says so, and at the end it says
/// the user is there. The voice button mutes and unmutes, asks for the tap a
/// browser needs, or shows that the device has no voice.
///
/// With [compact] it is a small card: the icon, the distance and the name
/// of the street, with the maneuver right after as a chip under it. The
/// voice button is not part of that card, see [NavigationVoiceButton].
///
/// It rebuilds itself from [controller] and takes no space when not
/// navigating.
class NavigationBanner extends StatelessWidget {
  /// Creates the banner.
  const NavigationBanner({
    super.key,
    required this.controller,
    this.style,
    this.showVoiceButton = true,
    this.showFooter = true,
    this.showThen = true,
    this.compact = false,
    this.footerActions = const [],
    this.iconBuilder,
  });

  /// The navigation to show.
  final NavigationController controller;

  /// Colors over the theme's. See [NavigationStyle].
  final NavigationStyle? style;

  /// Show the mute button. The [compact] card has none either way, put a
  /// [NavigationVoiceButton] next to it.
  final bool showVoiceButton;

  /// Show the time and distance left. Turn it off to show them somewhere
  /// else with a [NavigationEtaBar].
  final bool showFooter;

  /// Show the maneuver right after the next one when it comes close: a row
  /// in the full banner, a chip with the word and the icon under the
  /// [compact] card.
  final bool showThen;

  /// The small card: the icon, the distance and the street. The street is
  /// [NavStep.streetName] or its `ref`, with the exit in front on a
  /// roundabout. The whole instruction shows instead when the road has no
  /// name and for an arrival.
  final bool compact;

  /// Extra buttons at the end of the footer (stop, open in another app).
  final List<Widget> footerActions;

  /// Your own maneuver icons. [stop] is true for the arrival at a stop.
  final Widget Function(
    BuildContext context,
    NavStep step,
    Color color,
    double size,
    bool stop,
  )?
  iconBuilder;

  @override
  Widget build(BuildContext context) {
    return GpsTicker(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final step = controller.upcomingStep;
          if (!controller.isActive || step == null) {
            return const SizedBox.shrink();
          }
          return compact ? _compact(context, step) : _build(context, step);
        },
      ),
    );
  }

  Widget _icon(
    BuildContext context,
    NavStep step,
    Color color,
    double size,
    bool stop,
  ) {
    final custom = iconBuilder;
    if (custom != null) return custom(context, step, color, size, stop);
    return Icon(
      maneuverIcon(step, stop: stop),
      color: color,
      size: size,
    );
  }

  Widget _build(BuildContext context, NavStep step) {
    final s = NavigationStyle.resolve(context, style);
    final c = controller;
    final strings = c.strings;
    final units = c.settings.units;
    final on = s.onBannerColor;
    final arrived = c.arrived;
    final recalculating = c.recalculating;
    final then = arrived || recalculating || !showThen ? null : c.thenStep;
    final stop = step.isArrive && c.upcomingIndex < c.steps.length - 1;

    Widget? voiceButton;
    if (showVoiceButton) {
      final state = c.voiceState;
      if (state == VoiceState.unavailable) {
        voiceButton = IconButton(
          key: const ValueKey('nav-voice-none'),
          icon: Icon(Icons.voice_over_off, color: on.withValues(alpha: 0.6)),
          tooltip: strings.voiceUnavailable,
          onPressed: null,
        );
      } else if (state == VoiceState.needsTap && c.voiceEnabled) {
        voiceButton = IconButton(
          key: const ValueKey('nav-voice-tap'),
          icon: Icon(Icons.touch_app, color: on),
          tooltip: strings.voiceTapHint,
          onPressed: c.unlockVoice,
        );
      } else {
        voiceButton = IconButton(
          key: const ValueKey('nav-voice'),
          icon: Icon(
            c.voiceEnabled ? Icons.volume_up : Icons.volume_off,
            color: c.voiceEnabled ? on : on.withValues(alpha: 0.6),
          ),
          tooltip: c.voiceEnabled ? strings.mute : strings.unmute,
          onPressed: () => c.voiceEnabled = !c.voiceEnabled,
        );
      }
    }

    final titleStyle = s.instructionTextStyle.copyWith(
      color: on,
      fontWeight: FontWeight.w700,
      fontSize: 18,
    );
    final Widget main;
    if (recalculating) {
      main = Row(
        key: const ValueKey('nav-recalculating'),
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: on),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              strings.recalculating,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
        ],
      );
    } else if (arrived) {
      main = Row(
        key: const ValueKey('nav-arrived'),
        children: [
          Icon(Icons.flag, color: on, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.arrived(c.arrival),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
                if ((c.destinationName ?? '').isNotEmpty)
                  Text(
                    c.destinationName!,
                    key: const ValueKey('nav-arrived-name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: s.instructionTextStyle.copyWith(
                      color: on.withValues(alpha: 0.85),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      main = Row(
        key: const ValueKey('nav-turn'),
        children: [
          _icon(context, step, on, 40, stop),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.shortDistance(c.distanceToNextStep, units),
                  key: const ValueKey('nav-distance'),
                  maxLines: 1,
                  style: s.distanceTextStyle.copyWith(
                    color: on,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.1,
                  ),
                ),
                Text(
                  c.upcomingInstruction ?? '',
                  key: const ValueKey('nav-instruction'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: s.instructionTextStyle.copyWith(
                    color: on,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final labelStyle =
        Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 14);
    final Widget? footerText = showFooter ? _etaText(context, c, s) : null;
    final footerRow = footerText != null;
    final needsTap =
        c.voiceEnabled &&
        c.voiceState == VoiceState.needsTap &&
        showVoiceButton;

    return Material(
      key: const ValueKey('nav-banner'),
      elevation: s.bannerElevation,
      borderRadius: s.bannerBorderRadius,
      clipBehavior: Clip.antiAlias,
      color: s.footerColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: s.bannerColor,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 4, 10),
              child: Row(
                children: [
                  Expanded(child: main),
                  ?voiceButton,
                  // Nothing to show below (arrived): the buttons come up here
                  // instead of sitting alone on an empty strip.
                  if (!footerRow && footerActions.isNotEmpty)
                    IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(foregroundColor: on),
                      ),
                      child: IconTheme.merge(
                        data: IconThemeData(color: on),
                        child: Row(
                          key: const ValueKey('nav-actions-top'),
                          mainAxisSize: MainAxisSize.min,
                          children: footerActions,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (then != null)
            ColoredBox(
              key: const ValueKey('nav-then'),
              color: s.thenColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Text(
                      strings.thenLabel,
                      style: labelStyle.copyWith(color: s.onThenColor),
                    ),
                    const SizedBox(width: 8),
                    _icon(context, then, s.onThenColor, 20, false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.thenInstruction ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle.copyWith(color: s.onThenColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (c.gpsSignal != GpsSignal.good && !arrived)
            ColoredBox(
              key: const ValueKey('nav-gps'),
              color: s.offRouteColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(
                      c.gpsSignal == GpsSignal.lost
                          ? Icons.gps_off
                          : Icons.gps_not_fixed,
                      size: 18,
                      color: s.onOffRouteColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.gpsSignal == GpsSignal.lost
                            ? strings.gpsLost
                            : strings.gpsWeak,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle.copyWith(color: s.onOffRouteColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (c.offRoute &&
              !recalculating &&
              !arrived &&
              c.gpsSignal == GpsSignal.good)
            ColoredBox(
              key: const ValueKey('nav-off-route'),
              color: s.offRouteColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Text(
                  strings.offRoute,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle.copyWith(color: s.onOffRouteColor),
                ),
              ),
            ),
          if (needsTap)
            Material(
              color: s.voiceTapColor,
              child: InkWell(
                key: const ValueKey('nav-voice-tap-text'),
                onTap: c.unlockVoice,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.record_voice_over,
                        size: 18,
                        color: s.onVoiceTapColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          strings.voiceTap,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: labelStyle.copyWith(color: s.onVoiceTapColor),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (footerRow)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 4, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Expanded(child: footerText),
                    ...footerActions,
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What the compact card says under the distance.
  String _street(NavStep step) {
    final c = controller;
    final road = step.road;
    if (road.isEmpty || step.isArrive) return c.upcomingInstruction ?? '';
    final exit = step.exit;
    if (step.isRoundabout && exit != null && exit > 0) {
      return '${c.strings.ordinal(exit)} · $road';
    }
    return road;
  }

  Widget _compact(BuildContext context, NavStep step) {
    final s = NavigationStyle.resolve(context, style);
    final c = controller;
    final strings = c.strings;
    final on = s.onBannerColor;
    final arrived = c.arrived;
    final recalculating = c.recalculating;
    final then = arrived || recalculating || !showThen ? null : c.thenStep;
    final stop = step.isArrive && c.upcomingIndex < c.steps.length - 1;
    final labelStyle =
        Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 14);
    final titleStyle = s.instructionTextStyle.copyWith(
      color: on,
      fontWeight: FontWeight.w700,
      fontSize: 16,
    );

    final Widget main;
    if (recalculating) {
      main = Row(
        key: const ValueKey('nav-recalculating'),
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: on),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              strings.recalculating,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
        ],
      );
    } else if (arrived) {
      main = Row(
        key: const ValueKey('nav-arrived'),
        children: [
          Icon(Icons.flag, color: on, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              strings.arrived(c.arrival),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
        ],
      );
    } else {
      main = Row(
        key: const ValueKey('nav-turn'),
        children: [
          _icon(context, step, on, 44, stop),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.shortDistance(c.distanceToNextStep, c.settings.units),
                  key: const ValueKey('nav-distance'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: s.distanceTextStyle.copyWith(
                    color: on,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.1,
                  ),
                ),
                Text(
                  _street(step),
                  key: const ValueKey('nav-street'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: s.instructionTextStyle.copyWith(
                    color: on,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final Widget? footerText = showFooter ? _etaText(context, c, s) : null;
    final lost = c.gpsSignal != GpsSignal.good && !arrived;
    final offRoute =
        c.offRoute &&
        !recalculating &&
        !arrived &&
        c.gpsSignal == GpsSignal.good;

    // One line under the card's main row, for the GPS and off the route.
    Widget line(String key, IconData? icon, String text) => ColoredBox(
      key: ValueKey(key),
      color: s.offRouteColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: s.onOffRouteColor),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle.copyWith(color: s.onOffRouteColor),
              ),
            ),
          ],
        ),
      ),
    );

    final card = Material(
      key: const ValueKey('nav-banner'),
      elevation: s.bannerElevation,
      borderRadius: s.bannerBorderRadius,
      clipBehavior: Clip.antiAlias,
      color: s.footerColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: s.bannerColor,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(child: main),
                  if (footerText == null && footerActions.isNotEmpty)
                    IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(foregroundColor: on),
                      ),
                      child: IconTheme.merge(
                        data: IconThemeData(color: on),
                        child: Row(
                          key: const ValueKey('nav-actions-top'),
                          mainAxisSize: MainAxisSize.min,
                          children: footerActions,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (lost)
            line(
              'nav-gps',
              c.gpsSignal == GpsSignal.lost
                  ? Icons.gps_off
                  : Icons.gps_not_fixed,
              c.gpsSignal == GpsSignal.lost ? strings.gpsLost : strings.gpsWeak,
            ),
          if (offRoute) line('nav-off-route', null, strings.offRoute),
          if (footerText != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 4, 0),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Expanded(child: footerText),
                    ...footerActions,
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (then == null) return card;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Material(
              key: const ValueKey('nav-then-chip'),
              color: s.thenColor,
              elevation: s.bannerElevation / 2,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        strings.thenLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle.copyWith(color: s.onThenColor),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _icon(context, then, s.onThenColor, 20, false),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The time left, the distance left and the arrival time on one line. Null
/// when there is nothing to say: arrived, or no distance left.
Widget? _etaText(
  BuildContext context,
  NavigationController c,
  ResolvedNavigationStyle s,
) {
  if (c.arrived || c.remainingDistance <= 0) return null;
  final strings = c.strings;
  final eta = c.estimatedArrival;
  final dot = TextSpan(
    text: '  ·  ',
    style: TextStyle(color: s.footerMutedColor, fontWeight: FontWeight.w800),
  );
  // The time in the navigation's language, not the app's: a Greek banner
  // in an English app says 17:14, not 5:14 PM.
  String clock(DateTime time) => strings.clockTime(
    time,
    use24h: MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false,
  );
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: strings.shortDuration(c.remainingDuration.inSeconds.toDouble()),
          style: TextStyle(
            color: s.footerAccentColor,
            fontWeight: FontWeight.w800,
          ),
        ),
        dot,
        TextSpan(
          text: strings.shortDistance(c.remainingDistance, c.settings.units),
        ),
        if (eta != null) ...[
          dot,
          TextSpan(text: strings.arrivalTime(clock(eta))),
        ],
      ],
    ),
    key: const ValueKey('nav-eta'),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: s.footerTextStyle.copyWith(
      color: s.onFooterColor,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// The time left, the distance left and the arrival time on one slim line,
/// with your buttons at its end. What the footer of [NavigationBanner]
/// shows, as a widget of its own to put anywhere.
///
/// [NavigationMap] puts it along the bottom of the map with
/// [NavigationBannerLayout.compact]. With the full banner, turn
/// [NavigationBanner.showFooter] off so the same line does not show twice.
///
/// It rebuilds itself from [controller] and takes no space when not
/// navigating. Once arrived only the [actions] are left, at the end.
class NavigationEtaBar extends StatelessWidget {
  /// Creates the bar.
  const NavigationEtaBar({
    super.key,
    required this.controller,
    this.style,
    this.actions = const [],
    this.height = 44,
  });

  /// The navigation to show.
  final NavigationController controller;

  /// Colors over the theme's: the footer's.
  final NavigationStyle? style;

  /// Buttons at the end of the bar (stop, open in another app).
  final List<Widget> actions;

  /// The height of the bar.
  final double height;

  /// Whether a bar for [controller] has anything to show now: navigating,
  /// and either not arrived yet or with [hasActions].
  static bool showsFor(
    NavigationController controller, {
    bool hasActions = false,
  }) {
    if (!controller.isActive || controller.upcomingStep == null) return false;
    return hasActions ||
        (!controller.arrived && controller.remainingDistance > 0);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        if (!showsFor(c, hasActions: actions.isNotEmpty)) {
          return const SizedBox.shrink();
        }
        final s = NavigationStyle.resolve(context, style);
        final text = _etaText(context, c, s);
        final bar = Material(
          key: const ValueKey('nav-eta-bar'),
          elevation: s.bannerElevation,
          borderRadius: s.bannerBorderRadius,
          clipBehavior: Clip.antiAlias,
          color: s.footerColor,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: text == null ? 4 : 16,
                end: actions.isEmpty ? 16 : 4,
              ),
              child: Row(
                mainAxisSize: text == null
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                children: [
                  if (text != null) Expanded(child: text),
                  ...actions,
                ],
              ),
            ),
          ),
        );
        // Nothing to say (arrived): the buttons alone, not an empty strip.
        if (text == null) {
          return Align(
            alignment: AlignmentDirectional.centerEnd,
            heightFactor: 1,
            child: bar,
          );
        }
        return bar;
      },
    );
  }
}

/// The voice button as a round map button: it mutes and unmutes, asks for
/// the tap a browser needs, or shows that the device has no voice. The same
/// button the full [NavigationBanner] has inside.
///
/// [NavigationMap] puts it at the top end of the map with
/// [NavigationBannerLayout.compact]. It rebuilds itself from [controller]
/// and takes no space when not navigating.
class NavigationVoiceButton extends StatelessWidget {
  /// Creates the button.
  const NavigationVoiceButton({
    super.key,
    required this.controller,
    this.style,
  });

  /// The navigation whose voice it switches.
  final NavigationController controller;

  /// Colors over the theme's: the map buttons'.
  final NavigationStyle? style;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        if (!c.isActive || c.upcomingStep == null) {
          return const SizedBox.shrink();
        }
        final s = NavigationStyle.resolve(context, style);
        final strings = c.strings;
        final state = c.voiceState;
        final ink = s.onButtonColor;
        if (state == VoiceState.unavailable) {
          return FloatingActionButton.small(
            key: const ValueKey('nav-voice-none'),
            heroTag: null,
            backgroundColor: s.buttonColor,
            foregroundColor: ink.withValues(alpha: 0.5),
            tooltip: strings.voiceUnavailable,
            onPressed: null,
            child: const Icon(Icons.voice_over_off),
          );
        }
        if (state == VoiceState.needsTap && c.voiceEnabled) {
          return FloatingActionButton.small(
            key: const ValueKey('nav-voice-tap'),
            heroTag: null,
            backgroundColor: s.voiceTapColor,
            foregroundColor: s.onVoiceTapColor,
            tooltip: strings.voiceTapHint,
            onPressed: c.unlockVoice,
            child: const Icon(Icons.touch_app),
          );
        }
        return FloatingActionButton.small(
          key: const ValueKey('nav-voice'),
          heroTag: null,
          backgroundColor: s.buttonColor,
          foregroundColor: c.voiceEnabled ? ink : ink.withValues(alpha: 0.5),
          tooltip: c.voiceEnabled ? strings.mute : strings.unmute,
          onPressed: () => c.voiceEnabled = !c.voiceEnabled,
          child: Icon(c.voiceEnabled ? Icons.volume_up : Icons.volume_off),
        );
      },
    );
  }
}
