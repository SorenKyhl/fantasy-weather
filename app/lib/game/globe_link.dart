import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show EdgeInsets;

import '../globe/bar_values.dart';
import '../globe/controller.dart';
import '../globe/duel.dart';
import '../globe/effect.dart';
import '../globe/share.dart';
import 'model.dart';

/// What the game screens ask of the globe, and what the globe tells them.
/// The screens depend on this, not on the native channel, so widget tests
/// run with a fake and the channel can grow without touching the screens.
abstract class GlobeLink implements Listenable {
  bool get ready;
  String? get error;

  /// The city the player selected on the globe, by name.
  String? get selected;

  /// The metric the bars show now.
  Metric get metric;
  void setMetric(Metric metric);

  /// The one weather type that every bar shows. Null is "All": each bar
  /// shows the weather of its city's own place, in that weather's colour.
  Metric? get filter;
  void setFilter(Metric? filter);

  /// Where each visible city's bar top is on screen, in logical points.
  /// Null until the globe reports positions, and while the camera moves.
  Map<String, Offset>? get anchors;

  /// Shows this league's cities and their week on the globe: the bars rise
  /// or fall to it, and the camera stays. Without [animate] they cut.
  void setLeague(League league, {required bool animate});

  /// Flies to the city and selects it.
  void focus(String city);

  /// Shows two cities alone, mine left and theirs right, in the part of the
  /// screen between [top] and [bottom] (points from each edge). Sent once
  /// for each pair, never for each frame.
  void focusPair(
    RosterCity mine,
    RosterCity theirs, {
    required double top,
    required double bottom,
  });

  /// Back from two cities to all of them.
  void clearPair();

  /// How many times the player left a pair on the globe itself (a pinch).
  int get pairExits;

  /// True where the system draws menus: the app on a phone. False in a
  /// widget test, which uses the menu drawn in Flutter.
  bool get systemMenus;

  /// Opens the system share sheet with a line of text and a picture. [from]
  /// is the place of the button on the screen.
  Future<ShareOutcome?> share(String text, {Uint8List? png, Rect? from});

  /// Tells the globe that a sheet above it moves ([active]) or is still
  /// again, so it can draw less while the sheet moves. Edges only.
  void sheetActive(bool active);

  /// Clears the selection and returns the camera.
  void release();

  /// Moves the planet's centre by a fraction of the view: +y is down.
  void shift(Offset fraction);

  /// Records the globe's own presented frames for 16 seconds while the
  /// caller drives the screen. Null when the globe cannot measure.
  Future<Map<String, dynamic>?> measure();
}

/// The live globe, through the globe lane's [GlobeController].
class NativeGlobe extends ChangeNotifier implements GlobeLink {
  NativeGlobe(this.controller) {
    controller.addListener(_changed);
  }

  final GlobeController controller;
  bool _prepared = false;

  // The week to show, kept until the globe can take it.
  (League, bool)? _pending;

  // The week on the globe, to send again when the filter changes.
  League? _league;
  Metric? _filter;

  // The pair on the globe, by city id. Null when this side cleared it.
  (String, String)? _pair;
  PairEvent? _lastPair;
  int _exits = 0;
  Offset _shift = Offset.zero;

  /// The globe's capture, benchmark and measurement modes own the view:
  /// fixed poses, fixed layers. The game must change nothing there.
  bool get _tooling => controller.mode.isNotEmpty;

  void _changed() {
    if (controller.ready && !_prepared && !_tooling) {
      _prepared = true;
      // The game always shows the drafted cities as bars, from the low
      // home view that leaves black space for the matchup card.
      if (!controller.showingBars) controller.toggle(Effect.cityBars, true);
      controller.pose('home');
      if (_shift != Offset.zero) controller.center(_shift);
      if (_pending case (final league, _)?) setLeague(league, animate: false);
    }
    final event = controller.pair;
    if (!identical(event, _lastPair)) {
      _lastPair = event;
      // The globe cleared a pair that this side still shows: a pinch out.
      if (event != null &&
          event.state == PairState.cleared &&
          _pair == (event.left, event.right)) {
        _pair = null;
        _exits++;
      }
    }
    notifyListeners();
  }

  @override
  bool get ready => controller.ready;

  @override
  String? get error => controller.error;

  @override
  String? get selected => controller.city?.name;

  @override
  Metric get metric => Metric.values.byName(controller.metric.name);

  @override
  void setMetric(Metric metric) =>
      controller.setBars(metric: BarMetric.values.byName(metric.name));

  @override
  Metric? get filter => _filter;

  @override
  void setFilter(Metric? filter) {
    if (filter == _filter) return;
    _filter = filter;
    if (filter != null) setMetric(filter);
    if (_league case final league?) setLeague(league, animate: true);
    notifyListeners();
  }

  @override
  Map<String, Offset>? get anchors {
    if (controller.moving || controller.anchors.isEmpty) return null;
    return {
      for (final anchor in controller.anchors)
        if (anchor.visible) anchor.city.name: Offset(anchor.x, anchor.y),
    };
  }

  @override
  void setLeague(League league, {required bool animate}) {
    if (!controller.ready || _tooling) {
      _pending = (league, animate);
      return;
    }
    _pending = null;
    _league = league;
    unawaited(
      controller.setBarValues(
        [
          for (final team in [league.home, league.away])
            for (final city in team.cities)
              CityBarValues(
                id: cityId(city.name),
                ring: team == league.home
                    ? DraftRoster.mine
                    : DraftRoster.opponent,
                // With no filter each bar is pinned to its own weather.
                metric: _filter == null
                    ? BarMetric.values.byName(city.metricFor(Metric.rain).name)
                    : null,
                readings: {
                  for (final metric in Metric.values)
                    BarMetric.values.byName(metric.name): switch (city.weather(
                      metric,
                    )) {
                      final reading?
                          when reading.actual != null &&
                              reading.normal != null =>
                        BarReading.report(
                          reading.actual!,
                          reading.normal!,
                          reading.days,
                        ),
                      // No report, or no comparison: no bar. Never a zero.
                      _ => null,
                    },
                },
              ),
        ],
        animate: animate,
        // Weather at this minute belongs to the week in play only.
        liveWeather: league.live && !league.past,
      ),
    );
  }

  @override
  void focus(String city) => unawaited(controller.focusCity(cityId(city)));

  @override
  void focusPair(
    RosterCity mine,
    RosterCity theirs, {
    required double top,
    required double bottom,
  }) {
    if (!controller.ready || _tooling) return;
    // Each bar is the city's points in this place, in the colour of the
    // weather that scored them.
    DuelBar bar(RosterCity city) => DuelBar(
      id: cityId(city.name),
      points: city.scored?.points ?? 0,
      metric: BarMetric.values.byName(
        (city.slot.metric ?? city.scored?.winner ?? Metric.rain).name,
      ),
    );
    final left = bar(mine), right = bar(theirs);
    _pair = (left.id, right.id);
    unawaited(
      controller.focusPair(
        left: left,
        right: right,
        insets: EdgeInsets.only(top: top, bottom: bottom),
      ),
    );
  }

  @override
  void clearPair() {
    _pair = null;
    unawaited(controller.clearFocus());
  }

  @override
  int get pairExits => _exits;

  @override
  bool get systemMenus => true;

  @override
  Future<ShareOutcome?> share(String text, {Uint8List? png, Rect? from}) =>
      shareResult(text: text, png: png, sourceRect: from);

  @override
  void sheetActive(bool active) => controller.sheetActive(active);

  @override
  void release() => controller.back();

  @override
  void shift(Offset fraction) {
    if (fraction == _shift) return;
    _shift = fraction;
    if (controller.ready && !_tooling) controller.center(fraction);
  }

  @override
  Future<Map<String, dynamic>?> measure() => controller.measure(manual: true);

  @override
  void dispose() {
    controller.removeListener(_changed);
    super.dispose();
  }
}
