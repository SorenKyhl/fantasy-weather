import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'backend/api.dart';
import 'design/haptics.dart';
import 'globe_link.dart';
import 'model.dart';
import 'repository.dart';

enum GameTab {
  week('This week'),
  cities('My cities'),
  league('League');

  const GameTab(this.label);
  final String label;
}

/// A screen that opens above a tab.
enum GamePage { free, all, settings, scoring, result, draft, gallery }

/// True where the review tools are in the app: the component gallery, the
/// measured routes and the look development controls, in Settings. A
/// constant of the build, the same as the lab's: a normal release build
/// has none of them, and the compiler leaves their code out of it.
/// `--dart-define=LOOKDEV=true` puts them in a release build for review.
const reviewTools = !kReleaseMode || bool.fromEnvironment('LOOKDEV');

/// The state the screens share: the league, the tab, the open page and the
/// open city. It listens to the globe for taps and sends it discrete commands.
class GameController extends ChangeNotifier {
  GameController({required this.repository, required this.globe}) {
    _seen = globe.selected;
    globe.addListener(_globeChanged);
    _watch = repository.watch().listen((next) {
      league = next;
      best = next.bestLineup;
      free = next.free;
      // The week in play changed under a past week: the past week stays.
      if (past == null) _show(next);
      notifyListeners();
    });
  }

  final LeagueRepository repository;
  final GlobeLink globe;

  /// The picture of each team's manager, by team id, for the tables.
  /// Empty in the bundled sample.
  Map<String, Widget Function(double size)> pictures = const {};

  /// What a person did, for the record: an event of the backend's
  /// docs/events.md, by its whole name, and its flat properties.
  void Function(String event, Map<String, Object> properties)? onEvent;

  /// One city left the seven that count and another came in: [out] sits
  /// out, [back] counts again. For the screen's moment.
  void Function(String out, String back)? onBench;
  late final StreamSubscription<League> _watch;

  /// The league in the week in play: My cities and League read this.
  League? league;

  /// A week that ended, while This week shows it. Null on the week in play.
  League? past;

  /// What This week shows: [past], or the week in play.
  League? get shown => past ?? league;

  /// The week menu is open.
  bool weekMenu = false;

  /// The row of This week whose two cities are shown alone on the globe.
  /// Null when the list shows.
  int? duel;

  /// The part of the screen that a duel leaves to the globe, in points from
  /// the top and from the bottom. The shell sets it.
  (double, double) duelInsets = (0, 0);
  GameTab tab = GameTab.week;
  GamePage? page;

  /// The city whose card is open, by name.
  String? city;

  /// "The app's guess" is open under the scores.
  bool guessOpen = false;

  /// My cities: the city that waits for a place.
  String? picked;

  /// My cities: the free city whose swap sheet is open.
  String? adding;

  /// My cities: shown after a lineup change, until the next one.
  bool saved = false;

  /// My cities: what the last swap did, while it can be undone.
  String? swapped;

  /// My cities: why the last tap changed nothing.
  String? notice;

  /// Next week's lineup with the highest guess, or null when the manager
  /// has it. Worked out once for each league, not in a build.
  Map<String, Slot>? best;

  /// The free cities, the forecast's best first.
  List<CityInfo> free = const [];

  Metric get metric => globe.metric;
  String? _seen;
  bool _ready = false;

  // The metric This week shows, put back when a card or the full globe closes.
  Metric _weekMetric = Metric.rain;

  RosterCity? find(String? name) =>
      name == null ? null : shown?.home.city(name) ?? shown?.away.city(name);

  bool isMine(String name) => shown?.home.city(name) != null;

  bool _sent = false;

  /// Puts a week on This week and on the globe: its bars, and the weather
  /// of my best city in it.
  void _show(League week) {
    globe.setLeague(week, animate: _sent);
    _sent = true;
    _frame();
  }

  /// The bars on This week show the weather of my best city.
  void _frame() {
    final now = shown;
    if (now == null) return;
    _weekMetric = filter ?? now.barMetric;
    if (city == null) globe.setMetric(_weekMetric);
  }

  /// The weather type that every bar shows, or null for "All": each city
  /// in the colour of its own place. All at each start.
  Metric? get filter => globe.filter;

  void setFilter(Metric? next) {
    if (next == filter) return;
    _did('client.filter.changed', {
      'metric': next?.name ?? 'all',
      'before': filter?.name ?? 'all',
    });
    globe.setFilter(next);
    _frame();
    notifyListeners();
  }

  // The sheets that move now. The globe hears only the first and the last.
  final _moving = <Object>{};

  /// A sheet ([who]) starts to move, or is still again. The globe draws
  /// less while any sheet moves. Edges only, never for each frame.
  /// The rows sheet came to rest at another height.
  void sheetRests(String detent, {required String from, required String by}) =>
      onEvent?.call('client.sheet.resized', {
        'detent': detent,
        'from': from,
        'by': by,
      });

  // One record of a state change, whatever caused it.
  void _did(String event, [Map<String, Object> properties = const {}]) =>
      onEvent?.call(event, properties);

  // The two cities of a row, for the record of a pair.
  Map<String, Object> _pairOf(int row) {
    final rows = shown?.rows ?? const [];
    if (row >= rows.length) return {'row': row};
    return {
      'row': row,
      'city': rows[row].$1.name,
      'other_city': rows[row].$2.name,
    };
  }

  void sheetMoves(Object who, bool active) {
    final before = _moving.isNotEmpty;
    active ? _moving.add(who) : _moving.remove(who);
    if (_moving.isNotEmpty != before) globe.sheetActive(!before);
  }

  /// The globe rests behind My cities, League and their pages, as it does
  /// under a sheet that moves.
  @override
  void notifyListeners() {
    sheetMoves(#lists, tab != GameTab.week || page != null);
    super.notifyListeners();
  }

  // ---- Duel --------------------------------------------------------------

  /// The rows that can be compared, as indices into the shown week's rows.
  List<int> get _pairs {
    final rows = shown?.rows ?? const [];
    return [
      for (final (i, row) in rows.indexed)
        if (shown!.comparable(row)) i,
    ];
  }

  void _sendPair() {
    final at = duel, week = shown;
    if (at == null || week == null) return;
    final (mine, theirs) = week.rows[at];
    globe.focusPair(mine, theirs, top: duelInsets.$1, bottom: duelInsets.$2);
  }

  /// Shows the two cities of a row alone on the globe. A row with a side
  /// that has no score has no duel.
  void openDuel(int row) {
    if (!_pairs.contains(row) || duel == row) return;
    _did('client.duel.opened', {
      ..._pairOf(row),
      'from': duel == null ? 'row' : 'pair',
    });
    duel = row;
    guessOpen = false;
    weekMenu = false;
    // The globe gives the one haptic of a pair.
    _sendPair();
    notifyListeners();
  }

  /// The next pair ([step] 1) or the one before (-1). The globe turns to
  /// it from where it is.
  void stepDuel(int step) {
    final pairs = _pairs, at = duel;
    if (at == null || pairs.length < 2) return;
    final next = pairs[(pairs.indexOf(at) + step) % pairs.length];
    duel = next;
    _did('client.duel.stepped', {..._pairOf(next), 'step': step});
    _sendPair();
    notifyListeners();
  }

  /// Back to the list of all rows.
  void closeDuel({String by = 'app'}) {
    if (duel == null) return;
    _did('client.duel.closed', {'by': by});
    duel = null;
    globe.clearPair();
    notifyListeners();
  }

  void setWeekMenu(bool open) {
    if (weekMenu == open) return;
    if (open) {
      _did('client.week_menu.opened', {'menu': 'app'});
    } else {
      _did('client.week_menu.closed', {'menu': 'app'});
    }
    weekMenu = open;
    guessOpen = false;
    notifyListeners();
  }

  /// Shows another week on This week: a week that ended, frozen, or the
  /// week in play. The camera stays where it is.
  /// The system's own week menu opened. It closes without a word.
  void weekMenuOpened() => _did('client.week_menu.opened', {'menu': 'system'});

  /// The system's week menu went away with no choice.
  void weekMenuClosed() => _did('client.week_menu.closed', {'menu': 'system'});

  Future<void> selectWeek(int week) async {
    weekMenu = false;
    final live = league;
    final before = shown?.week;
    if (live != null && before != null) {
      _did('client.week.selected', {
        'chosen_week': week,
        'before': before,
        'chosen_past': week != live.week,
        'changed': week != before,
      });
    }
    if (live == null || week == before) {
      notifyListeners();
      return;
    }
    if (city != null) closeCity(by: 'week');
    if (duel != null) closeDuel(by: 'week');
    guessOpen = false;
    past = week == live.week ? null : await repository.pastWeek(week);
    _show(shown!);
    notifyListeners();
  }

  void show(GameTab next) {
    if (tab == next && page == null) return;
    if (city != null) closeCity(by: 'tab');
    if (duel != null) closeDuel(by: 'tab');
    tab = next;
    page = null;
    guessOpen = false;
    weekMenu = false;
    picked = null;
    adding = null;
    notice = null;
    saved = false;
    globe.setMetric(_weekMetric);
    notifyListeners();
  }

  // The page that How scoring works was opened from: Settings, or none.
  GamePage? _under;

  void open(GamePage next) {
    if (next == GamePage.scoring) _under = page;
    page = next;
    picked = null;
    notice = null;
    notifyListeners();
  }

  /// One step back: the swap sheet, then the page.
  void back() {
    if (adding != null) {
      _did('client.swap.cancelled', {'add_city': adding!});
      adding = null;
    } else if (page == GamePage.all) {
      page = GamePage.free;
    } else if (page == GamePage.gallery) {
      page = GamePage.settings;
    } else if (page == GamePage.scoring) {
      page = _under;
    } else {
      page = null;
    }
    notifyListeners();
  }

  /// The score that the app's guess points at: mine, or theirs.
  bool guessMine = true;

  /// A tap on a score: the guess opens at it, moves to it, or closes when
  /// it was there.
  void showGuess(bool mine) {
    if (guessOpen && guessMine == mine) return toggleGuess(false);
    guessMine = mine;
    guessOpen = true;
    _did('client.guess.toggled', {
      'open': true,
      'side': mine ? 'mine' : 'theirs',
    });
    notifyListeners();
  }

  void toggleGuess([bool? open, String by = 'tap']) {
    final next = open ?? !guessOpen;
    if (next == guessOpen) return;
    _did('client.guess.toggled', {'open': next, 'by': by});
    guessOpen = next;
    notifyListeners();
  }

  int _pairExits = 0;

  void _globeChanged() {
    // A pinch out of a pair on the globe is the way back to the list too.
    if (globe.pairExits != _pairExits) {
      _pairExits = globe.pairExits;
      if (duel != null && city == null) {
        _did('client.duel.closed', {'by': 'pinch'});
        duel = null;
        notifyListeners();
      }
    }
    // The globe takes no command before it is ready: give it the week's
    // bars then.
    if (globe.ready && !_ready) {
      _ready = true;
      _frame();
    }
    final now = globe.selected;
    if (now != _seen) {
      _seen = now;
      if (now == null) {
        if (city != null) closeCity(by: 'globe');
      } else if (now != city && find(now) != null && tab == GameTab.week) {
        openCity(now, from: 'bar');
      }
    }
    notifyListeners();
  }

  /// The tap that asks for it gives the haptic: a label or a name here, a
  /// bar on the globe.
  void openCity(String name, {String from = 'list'}) {
    final entry = find(name);
    if (entry == null) return;
    onEvent?.call('client.city.opened', {'city': name, 'from': from});
    _cityOpened.reset();
    _cityOpened.start();
    city = name;
    guessOpen = false;
    // Bars, callouts and the card must speak about the same weather.
    globe.setMetric(entry.metricFor(metric));
    // One city takes the place of two. The pair is back when it closes.
    if (duel != null) globe.clearPair();
    globe.focus(name);
    notifyListeners();
  }

  final _cityOpened = Stopwatch();

  void closeCity({String by = 'app'}) {
    final open = city;
    if (open == null) return;
    _did('client.city.closed', {
      'city': open,
      'by': by,
      'open_ms': _cityOpened.elapsedMilliseconds,
    });
    city = null;
    globe.release();
    globe.setMetric(_weekMetric);
    // Back under the card is the pair it was opened from.
    _sendPair();
    notifyListeners();
  }

  // ---- Next week ----------------------------------------------------------

  // The button that asked for the change gave its haptic.
  void _changed() {
    saved = true;
    notice = null;
  }

  /// A tap on one of my cities: the first tap picks it, a tap on another
  /// city exchanges their places.
  Future<void> pick(String name) async {
    final first = picked;
    final next = league?.next ?? const {};
    // Two cities in the same kind of place have nothing to exchange: the
    // pick moves to the second one.
    if (first == null || first == name || next[first] == next[name]) {
      picked = first == name ? null : name;
      _did('client.lineup.city_picked', {
        'city': name,
        'slot': ?next[name]?.name,
        'picked': picked != null,
      });
      notice = null;
      saved = false;
      Haptics.play(Haptic.select);
      notifyListeners();
      return;
    }
    picked = null;
    await _change(() async {
      if (await repository.exchange(first, name)) {
        final a = next[first], b = next[name];
        if (a != null && b != null && a.starts != b.starts) {
          a.starts ? onBench?.call(first, name) : onBench?.call(name, first);
        }
        swapped = null;
        _changed();
        Haptics.play(Haptic.success);
      } else {
        saved = false;
        notice = _refusal(first, name);
        _did('client.lineup.refused', {
          'city': first,
          'other_city': name,
          'reason': notice!,
        });
        Haptics.play(Haptic.warning);
      }
    });
    notifyListeners();
  }

  /// Runs one change of the lineup. When the server refuses it, the line
  /// under the title says why in the server's own words, with the
  /// reference that support asks for.
  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
    } on ApiFailure catch (failure) {
      saved = false;
      notice = '${failure.userMessage} ${failure.ref}'.trim();
      _did('client.lineup.refused', {
        'reason': failure.code,
        'ref': failure.ref,
      });
      Haptics.play(Haptic.warning);
    }
  }

  /// Names the city and the place it cannot score in.
  String _refusal(String a, String b) {
    final now = league!;
    for (final (city, other) in [(a, b), (b, a)]) {
      final place = now.next[other];
      if (place != null && place.starts && now.guess(city, place) == null) {
        return switch (place.metric) {
          Metric.rain => '$city can’t score rain',
          Metric.snow => '$city can’t score snow',
          Metric.temperature => '$city can’t score temp',
          null => '$city can’t score next week',
        };
      }
    }
    return 'Couldn’t change the lineup';
  }

  Future<void> useBest() async {
    final lineup = best;
    if (lineup == null) return;
    picked = null;
    swapped = null;
    final before = league?.next ?? const {};
    await _change(() async {
      await repository.setLineup(lineup);
      _changed();
      // The first city that the suggestion moved, and where it went.
      for (final entry in lineup.entries) {
        if (before[entry.key] != entry.value) {
          onEvent?.call('client.lineup.suggestion_used', {
            'city': entry.key,
            'slot': entry.value.name,
          });
          break;
        }
      }
    });
    notifyListeners();
  }

  void startSwap(String free) {
    _did('client.swap.started', {
      'add_city': free,
      'from': page == GamePage.all ? 'all' : 'free',
    });
    adding = free;
    notifyListeners();
  }

  Future<void> swapIn(String free, String out) async {
    adding = null;
    page = null;
    picked = null;
    await _change(() async {
      await repository.swapIn(free, out);
      swapped = '$free in, $out out';
      _changed();
    });
    notifyListeners();
  }

  Future<void> undo() async {
    swapped = null;
    picked = null;
    await _change(() async {
      await repository.undo();
      _changed();
    });
    notifyListeners();
  }

  /// The result page shows: true when this is the manager's first view of
  /// that week's final result. Seen from then on, with or without motion.
  Future<bool> seeResult() async {
    final last = league?.lastWeek;
    return last != null && await repository.seeResult(last.week);
  }

  /// Review only: Monday morning again, as if nobody saw the result.
  void replayResult() {
    final sample = repository;
    if (sample is! SampleLeagueRepository) return;
    sample.seen.forget();
    preview('monday');
  }

  /// Review only: the sample league at another moment of the week.
  void preview(String state) {
    final sample = repository;
    if (sample is! SampleLeagueRepository) return;
    if (city != null) closeCity(by: 'preview');
    tab = GameTab.week;
    past = null;
    page = state == 'monday' ? GamePage.result : null;
    guessOpen = false;
    sample.show(state);
    notifyListeners();
  }

  @override
  void dispose() {
    globe.removeListener(_globeChanged);
    unawaited(_watch.cancel());
    super.dispose();
  }
}
