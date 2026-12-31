import 'dart:async';

import '../model.dart';
import '../repository.dart';
import 'api.dart';
import 'league_mapper.dart';
import 'source.dart';
import 'tracker.dart';

/// A league on the backend: read from Firestore as it changes, changed
/// through the API only. Every change is to the lineup of the week after
/// the week in play. A failed change throws an [ApiFailure].
class BackendLeagueRepository implements LeagueRepository {
  BackendLeagueRepository({
    required this.source,
    required this.api,
    required this.leagueId,
    required this.myTeam,
    SeenResults? seen,
    Tracker? tracker,
    this.sample = false,
    this.uid,
  }) : seen = seen ?? SeenResults(),
       tracker = tracker ?? DebugTracker();

  /// The person's own id: where the backend keeps what they saw.
  final String? uid;

  /// A look around the sample league: nothing in it can be changed, and
  /// the app says so itself, with no call to the API.
  final bool sample;

  void _mayChange() {
    if (!sample) return;
    throw const ApiFailure(
      code: 'client/sample',
      userMessage: 'The sample league can’t be changed.',
      ref: '',
      status: 0,
      route: '',
    );
  }

  /// Each change is recorded after the API confirms it.
  final Tracker tracker;

  int get _next => (_week ?? 0) + 1;

  final BackendSource source;
  final ApiClient api;
  final String leagueId, myTeam;

  /// The backend has no field for this yet: it stays on the phone.
  final SeenResults seen;

  String get _path => 'leagues/$leagueId';

  final _subs = <StreamSubscription<Object?>>[];
  final _weekSubs = <StreamSubscription<Object?>>[];
  final _out = StreamController<League>.broadcast();
  League? _league;
  bool _started = false;

  // The newest of each document that a league is made from.
  Map<String, dynamic>? _doc, _standings, _rates;
  List<Doc>? _upcoming;
  List<Doc>? _teams, _matchups, _lineups, _rosters;
  List<Map<String, dynamic>>? _earlier;

  // The daily reports of each city in the two lineups of my game.
  final _reports = <String, List<Map<String, dynamic>>?>{};
  final _reportSubs = <String, StreamSubscription<Object?>>{};
  Map<String, Map<String, dynamic>>? _cities;
  Map<int, String> _starts = const {};
  int? _week;

  // The week on screen: the week in play, or week 1 before the season.
  int? _shown;

  // What the last change replaced, for one undo.
  Future<void> Function()? _undo;

  @override
  Stream<League> watch() {
    late final StreamController<League> out;
    StreamSubscription<League>? changes;
    out = StreamController<League>(
      onListen: () {
        if (_league case final league?) out.add(league);
        changes = _out.stream.listen(out.add, onError: out.addError);
        _start();
      },
      onCancel: () async {
        await changes?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

  void _listen<T>(
    List<StreamSubscription<Object?>> into,
    Stream<T> stream,
    void Function(T value) take,
  ) => into.add(
    stream.listen((value) {
      take(value);
      _emit();
    }, onError: _out.addError),
  );

  void _start() {
    if (_started) return;
    _started = true;
    unawaited(
      Future.wait([
        source.getDocument('app_config/mobile').then((config) {
          _rates = config?['scoring_rates'] as Map<String, dynamic>?;
        }),
        source.getCollection('cities').then((cities) {
          _cities = {for (final city in cities) city.id: city.data};
        }),
        source.getCollection('$_path/weeks').then((weeks) {
          _starts = {
            for (final week in weeks)
              int.parse(week.id): week.data['start_date'] as String,
          };
        }),
      ]).then((_) {
        _listen(_subs, source.document(_path), (doc) {
          _doc = doc;
          final week = doc?['current_week'] as int?;
          if (week != null && week != _week) _watchWeek(week);
        });
        _listen(_subs, source.collection('$_path/teams'), (v) => _teams = v);
        _listen(
          _subs,
          source.document('$_path/standings/current'),
          (v) => _standings = v ?? const {},
        );
      }, onError: _out.addError),
    );
  }

  /// The week in play changed: its games, lineups and reports, the rosters
  /// of the week after it, and my games of the weeks before.
  void _watchWeek(int week) {
    for (final sub in _weekSubs) {
      unawaited(sub.cancel());
    }
    _weekSubs.clear();
    _week = week;
    _matchups = _lineups = _rosters = null;
    _earlier = null;
    _watchReports(const {});
    // Before the season the first week shows, with no score yet.
    final shown = _shown = week < 1 ? 1 : week;
    final start = _starts[shown];
    if (start == null) return;
    final at = '$_path/weeks/$shown';
    _listen(_weekSubs, source.collection('$at/matchups'), (v) {
      _matchups = v;
      _watchReports(_cityIds());
    });
    _listen(_weekSubs, source.collection('$at/lineups'), (v) {
      _lineups = v;
      _watchReports(_cityIds());
    });
    _listen(
      _weekSubs,
      source.collection('$_path/weeks/${week + 1}/lineups'),
      (v) => _rosters = v,
    );
    // Next week's games hold the server's projection for my lineup.
    _listen(
      _weekSubs,
      source.collection('$_path/weeks/${week + 1}/matchups'),
      (v) => _upcoming = v,
    );
    unawaited(
      Future.wait([
        for (var n = 1; n < week; n++)
          source.getCollection('$_path/weeks/$n/matchups'),
      ]).then((weeks) {
        _earlier = [
          for (final matchups in weeks)
            for (final matchup in matchups)
              if (_mine(matchup.data)) matchup.data,
        ];
        _emit();
      }, onError: _out.addError),
    );
  }

  /// The cities of my team and of the team it plays, in the week in play.
  Set<String> _cityIds() {
    final game = _matchups?.where((m) => _mine(m.data)).firstOrNull?.data;
    final teams = {myTeam, game?['home_team_id'], game?['away_team_id']};
    return {
      for (final lineup in _lineups ?? const <Doc>[])
        if (teams.contains(lineup.id))
          ...(lineup.data['slots'] as Map<String, dynamic>? ?? const {}).values
              .cast<String>(),
    };
  }

  void _watchReports(Set<String> cities) {
    for (final city in _reportSubs.keys.toSet().difference(cities)) {
      unawaited(_reportSubs.remove(city)?.cancel());
      _reports.remove(city);
    }
    final start = _starts[_shown];
    if (start == null) return;
    for (final city in cities.difference(_reportSubs.keys.toSet())) {
      _reports[city] = null;
      _reportSubs[city] = source
          .readings(city, start, addDays(start, 6))
          .listen((reports) {
            _reports[city] = reports;
            _emit();
          }, onError: _out.addError);
    }
  }

  bool _mine(Map<String, dynamic> matchup) =>
      matchup['home_team_id'] == myTeam || matchup['away_team_id'] == myTeam;

  void _emit() {
    final week = _shown, start = _starts[_shown];
    if (_doc == null ||
        _teams == null ||
        _standings == null ||
        _matchups == null ||
        _lineups == null ||
        _rosters == null ||
        _reports.isEmpty ||
        _reports.values.any((reports) => reports == null) ||
        _earlier == null ||
        _cities == null ||
        week == null ||
        start == null) {
      return;
    }
    final league = leagueFrom(
      LeagueDocs(
        id: leagueId,
        league: _doc!,
        teams: _teams!,
        myTeam: myTeam,
        week: week,
        weekStart: start,
        nextStart: _starts[(_week ?? 0) + 1],
        matchups: _matchups!,
        lineups: _lineups!,
        rosters: _rosters!,
        standings: _standings,
        cities: _cities!,
        readings: [for (final reports in _reports.values) ...reports!],
        earlier: _earlier!,
        upcoming: _upcoming?.where((m) => _mine(m.data)).firstOrNull?.data,
        rates: _rates,
      ),
    );
    _league = league;
    _out.add(league);
  }

  @override
  Future<League> pastWeek(int week) async {
    final start = _starts[week]!;
    final at = '$_path/weeks/$week';
    final (matchups, lineups) = await (
      source.getCollection('$at/matchups'),
      source.getCollection('$at/lineups'),
    ).wait;
    final game = matchups.where((m) => _mine(m.data)).firstOrNull?.data;
    final teams = {myTeam, game?['home_team_id'], game?['away_team_id']};
    final readings = await Future.wait([
      for (final lineup in lineups)
        if (teams.contains(lineup.id))
          for (final city
              in (lineup.data['slots'] as Map<String, dynamic>).values)
            source.readings(city as String, start, addDays(start, 6)).first,
    ]);
    return leagueFrom(
      LeagueDocs(
        id: leagueId,
        league: _doc!,
        teams: _teams!,
        myTeam: myTeam,
        week: week,
        weekStart: start,
        nextStart: _starts[(_week ?? week) + 1],
        matchups: matchups,
        lineups: lineups,
        rosters: _rosters ?? const [],
        standings: _standings,
        cities: _cities!,
        readings: [for (final reports in readings) ...reports],
        earlier: _earlier ?? const [],
        rates: _rates,
      ),
    );
  }

  // ---- Changes: next week's lineup, through the API ------------------------

  String _id(String name) =>
      _cities!.entries.firstWhere((city) => city.value['name'] == name).key;

  bool _canScore(String name, Slot slot) {
    final metric = slot.metric;
    if (metric == null) return true;
    final eligible = _cities![_id(name)]?['eligible'] as Map<String, dynamic>?;
    return eligible?[metric.name] != false;
  }

  /// The backend's slots for a lineup: the first rain city is "rain_1".
  Map<String, String> _slots(Map<String, Slot> lineup) {
    final keys = [...slotKeys];
    return {
      for (final entry in lineup.entries)
        keys.removeAt(keys.indexWhere((key) => slotOf(key) == entry.value)):
            _id(entry.key),
    };
  }

  Future<void> _save(Map<String, Slot> lineup) =>
      api.put('/leagues/$leagueId/lineup', {'slots': _slots(lineup)});

  @override
  Future<bool> exchange(String a, String b) async {
    final next = _league?.next ?? const {};
    final placeA = next[a], placeB = next[b];
    if (placeA == null || placeB == null) return false;
    if (placeA == placeB) return true;
    if (!_canScore(a, placeB) || !_canScore(b, placeA)) return false;
    await setLineup({
      for (final entry in next.entries)
        entry.key: entry.key == a
            ? placeB
            : entry.key == b
            ? placeA
            : entry.value,
    });
    return true;
  }

  @override
  Future<void> setLineup(Map<String, Slot> lineup) async {
    _mayChange();
    final before = _league?.next;
    await _save(lineup);
    tracker.track(
      'client.lineup.saved',
      leagueId: leagueId,
      week: _next,
      properties: {
        'changed_slots': [
          for (final entry in lineup.entries)
            if (before?[entry.key] != entry.value) entry.key,
        ].length,
      },
    );
    _undo = before == null ? null : () => _save(before);
  }

  @override
  Future<void> swapIn(String free, String out) async {
    _mayChange();
    Future<void> swap(String drop, String add, {bool undo = false}) =>
        api.post('/leagues/$leagueId/swaps', {
          'drop_city_id': _id(drop),
          'add_city_id': _id(add),
          if (undo) 'undo': true,
        });
    await swap(out, free);
    Map<String, Object> cities(String drop, String add) => {
      'drop_city_id': _id(drop),
      'add_city_id': _id(add),
    };
    tracker.track(
      'client.swap.made',
      leagueId: leagueId,
      week: _next,
      properties: cities(out, free),
    );
    _undo = () async {
      await swap(free, out, undo: true);
      tracker.track(
        'client.swap.undone',
        leagueId: leagueId,
        week: _next,
        properties: cities(free, out),
      );
    };
  }

  @override
  Future<void> undo() async {
    final undo = _undo;
    if (undo == null) return;
    _undo = null;
    await undo();
  }

  @override
  Future<bool> seeResult(int week) async {
    // A look around keeps it on the phone. A member's own league keeps it
    // with the member, so a second phone knows it too.
    if (sample || uid == null) return seen.see('$leagueId/$week');
    try {
      final member = await source.getDocument('$_path/members/$uid');
      if ((member?['last_seen_result_week'] as int? ?? 0) >= week) {
        // Seen on some phone: this phone knows it now.
        seen.see('$leagueId/$week');
        return false;
      }
      await api.put('/leagues/$leagueId/seen', {'week': week});
      seen.see('$leagueId/$week');
      return true;
    } on Exception {
      // No answer: the phone's own record decides.
      return seen.see('$leagueId/$week');
    }
  }

  @override
  void dispose() {
    for (final sub in [..._subs, ..._weekSubs, ..._reportSubs.values]) {
      unawaited(sub.cancel());
    }
    unawaited(_out.close());
  }
}
