import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'model.dart';

/// Everything the game screens read or change. The screens never see where
/// the data lives, so a Firestore implementation can replace the sample:
/// [watch] maps to a document snapshot stream and the changes to writes.
/// Every change is to next week's lineup: this week's is locked.
abstract interface class LeagueRepository {
  /// The league as it is now, then again after every change.
  Stream<League> watch();

  /// Exchanges the places of two of the manager's cities. Returns false, and
  /// changes nothing, when one of them cannot score in the other's place.
  Future<bool> exchange(String a, String b);

  /// Replaces the whole lineup.
  Future<void> setLineup(Map<String, Slot> lineup);

  /// Takes a free city for one of the manager's own, in the place the best
  /// lineup of the new eight gives it. One [undo] puts the whole lineup back.
  Future<void> swapIn(String free, String out);

  /// Puts back the lineup from before the last change.
  Future<void> undo();

  /// The league as it stood at the end of a week that ended: that week's
  /// opponent, scores and weather. It does not change again.
  Future<League> pastWeek(int week);

  /// Records that the manager saw the final result of [week]. True the
  /// first time only, so the screen can mark that one view. A backend keeps
  /// this with the account and the league, not with the phone: one field on
  /// the member's document (the last week whose result was seen), set in a
  /// transaction that returns whether it changed.
  Future<bool> seeResult(int week);

  void dispose();
}

/// What the manager saw, kept on this phone: one key in one small file.
/// With no file it lasts until the app closes.
class SeenResults {
  SeenResults([this.file]) {
    try {
      final saved = file?.existsSync() ?? false
          ? jsonDecode(file!.readAsStringSync())
          : null;
      if (saved case {_key: final List<dynamic> list}) {
        _seen.addAll(list.whereType<String>());
      }
    } on Exception {
      // A file that cannot be read counts as nothing seen.
    }
  }

  /// In the app's own support folder, which the system keeps.
  factory SeenResults.onDevice() => SeenResults(
    File(
      '${Directory.systemTemp.parent.path}'
      '/Library/Application Support/seen-results.json',
    ),
  );

  static const _key = 'seenResults';
  final File? file;
  final _seen = <String>{};

  /// True the first time for [id], and never again.
  bool see(String id) {
    if (!_seen.add(id)) return false;
    try {
      file?.parent.createSync(recursive: true);
      file?.writeAsStringSync(jsonEncode({_key: _seen.toList()}));
    } on FileSystemException {
      // Not saved: it is seen until the app closes.
    }
    return true;
  }

  /// Review only: every result counts as new again.
  void forget() {
    _seen.clear();
    try {
      if (file?.existsSync() ?? false) file!.deleteSync();
    } on FileSystemException {
      // Nothing to remove.
    }
  }
}

/// One bundled league held in memory. The numbers come from the repository's
/// scorer (see test/game/tool/build-sample-league.mjs). Changes last until
/// the app closes. No network, no account.
class SampleLeagueRepository implements LeagueRepository {
  SampleLeagueRepository(
    this._source, {
    String state = 'sunday',
    SeenResults? seen,
  }) : seen = seen ?? SeenResults(),
       _league = League.fromJson(_source, state: state);

  factory SampleLeagueRepository.decode(String source, {SeenResults? seen}) =>
      SampleLeagueRepository(
        jsonDecode(source) as Map<String, dynamic>,
        seen: seen,
      );

  static const asset = 'assets/ui/sample-league.json';

  /// The bundled moments of the week, for review.
  static const states = {
    'monday': 'Monday morning',
    'midweek': 'Wednesday',
    'sunday': 'Sunday night',
  };

  static Future<SampleLeagueRepository> load([AssetBundle? bundle]) async =>
      SampleLeagueRepository.decode(
        await (bundle ?? rootBundle).loadString(asset),
        seen: SeenResults.onDevice(),
      );

  /// The results that the manager saw.
  final SeenResults seen;

  final Map<String, dynamic> _source;
  League _league;
  Map<String, Slot>? _before;
  final _changes = StreamController<League>.broadcast();

  @override
  Stream<League> watch() {
    // The listener joins the changes at once, so none is lost between the
    // first value and the next.
    late final StreamController<League> out;
    StreamSubscription<League>? changes;
    out = StreamController<League>(
      onListen: () {
        out.add(_league);
        changes = _changes.stream.listen(out.add);
      },
      onCancel: () async {
        await changes?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

  /// Shows the same league at another moment of the week. The next lineup
  /// stays as the manager left it.
  void show(String state) {
    _league = League.fromJson(_source, state: state).withNext(_league.next);
    _changes.add(_league);
  }

  void _set(Map<String, Slot> lineup) {
    _before = _league.next;
    _league = _league.withNext(lineup);
    _changes.add(_league);
  }

  @override
  Future<bool> exchange(String a, String b) async {
    final next = _league.next;
    final placeA = next[a], placeB = next[b];
    if (placeA == null || placeB == null) return false;
    if (placeA == placeB) return true;
    bool fits(String city, Slot slot) =>
        !slot.starts || _league.guess(city, slot) != null;
    if (!fits(a, placeB) || !fits(b, placeA)) return false;
    _set({...next, a: placeB, b: placeA});
    return true;
  }

  @override
  Future<void> setLineup(Map<String, Slot> lineup) async => _set(lineup);

  @override
  Future<void> swapIn(String free, String out) async {
    final place = _league.next[out];
    if (place == null || _league.next.containsKey(free)) return;
    final lineup = {
      for (final entry in _league.next.entries)
        if (entry.key == out) free: place else entry.key: entry.value,
    };
    // The new city goes at once to the place the best lineup of the new
    // eight gives it. The others move with it where that scores more.
    final best = _league.withNext(lineup).bestLineup;
    if (best != null) {
      lineup.addAll(best);
    } else if (place.starts && _league.guess(free, place) == null) {
      // No lineup scores more, and a city never holds a place it cannot
      // score in: it sits out, and the city that sat out takes the place.
      final resting = lineup.entries
          .where((entry) => entry.value == Slot.bench)
          .map((entry) => entry.key)
          .firstOrNull;
      if (resting != null && _league.guess(resting, place) != null) {
        lineup[free] = Slot.bench;
        lineup[resting] = place;
      }
    }
    _set(lineup);
  }

  @override
  Future<void> undo() async {
    final before = _before;
    if (before == null) return;
    _before = null;
    _league = _league.withNext(before);
    _changes.add(_league);
  }

  @override
  Future<League> pastWeek(int week) async =>
      League.fromJson(_source, state: 'week$week');

  @override
  Future<bool> seeResult(int week) async => seen.see('${_league.id}/$week');

  @override
  void dispose() => unawaited(_changes.close());
}
