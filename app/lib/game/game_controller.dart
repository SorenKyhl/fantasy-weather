import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'globe_link.dart';
import 'model.dart';
import 'repository.dart';

enum GameTab {
  home('Home'),
  matchup('Matchup'),
  team('Team'),
  cities('Cities'),
  league('League');

  const GameTab(this.label);
  final String label;
}

/// The state both screens share: the league, the tab, the bar metric and the
/// open city. It listens to the globe for taps and sends it discrete commands.
class GameController extends ChangeNotifier {
  GameController({required this.repository, required this.globe}) {
    _seen = globe.selected;
    globe.addListener(_globeChanged);
    _watch = repository.watch().listen((next) {
      league = next;
      notifyListeners();
    });
  }

  final LeagueRepository repository;
  final GlobeLink globe;
  late final StreamSubscription<League> _watch;

  League? league;
  GameTab tab = GameTab.home;

  /// The city whose card is open, by name.
  String? city;

  /// Shown on the card after a refused lineup change, until the next change.
  String? notice;

  Metric get metric => globe.metric;
  String? _seen;

  // The metric the player chose on Home, put back when a card closes.
  Metric? _homeMetric;

  RosterCity? find(String? name) =>
      name == null ? null : league?.home.city(name) ?? league?.away.city(name);

  bool isMine(String name) => league?.home.city(name) != null;

  void show(GameTab next) {
    if (tab == next) return;
    tab = next;
    notifyListeners();
  }

  void setMetric(Metric next) {
    if (next == metric) return;
    globe.setMetric(next);
    notifyListeners();
  }

  void _globeChanged() {
    final now = globe.selected;
    if (now != _seen) {
      _seen = now;
      if (now == null) {
        if (city != null) closeCity();
      } else if (now != city && find(now) != null) {
        // The globe gives its own light tap when a finger selects a city.
        openCity(now, haptic: false);
      }
    }
    notifyListeners();
  }

  void openCity(String name, {bool haptic = true}) {
    final entry = find(name);
    if (entry == null) return;
    if (city == null) _homeMetric = metric;
    city = name;
    notice = null;
    if (haptic) unawaited(HapticFeedback.selectionClick());
    // Bars, callouts and the card must speak about the same weather.
    globe.setMetric(entry.metricFor(metric));
    globe.focus(name);
    notifyListeners();
  }

  void closeCity() {
    if (city == null) return;
    city = null;
    notice = null;
    globe.release();
    if (_homeMetric case final chosen?) globe.setMetric(chosen);
    _homeMetric = null;
    notifyListeners();
  }

  Future<void> setStarting(bool starting) async {
    final name = city;
    if (name == null || !isMine(name)) return;
    unawaited(HapticFeedback.lightImpact());
    final done = await repository.setStarting(name, starting: starting);
    notice = done ? null : _refusal(name);
    notifyListeners();
  }

  /// Why Start did nothing, as the next step: a city takes only a place it
  /// can score in, so it names the places that a bench would open for it.
  String _refusal(String name) {
    final readings = league?.home.city(name)?.readings ?? const {};
    final places = [
      for (final slot in Slot.values)
        if (slot.starts && readings[slot]?.points != null) slot.label,
    ];
    return switch (places.length) {
      0 => 'This city can’t score this week',
      4 => 'Bench another city first',
      1 => 'Bench the ${places.single} city first',
      _ =>
        'Bench a ${places.sublist(0, places.length - 1).join(', ')} '
            'or ${places.last} city first',
    };
  }

  @override
  void dispose() {
    globe.removeListener(_globeChanged);
    unawaited(_watch.cancel());
    super.dispose();
  }
}
