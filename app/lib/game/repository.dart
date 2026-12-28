import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'model.dart';

/// Everything the game screens read or change. The screens never see where
/// the data lives, so a Firestore implementation can replace the sample:
/// [watch] maps to a document snapshot stream and [setStarting] to a write.
abstract interface class LeagueRepository {
  /// The league as it is now, then again after every change.
  Stream<League> watch();

  /// Moves one of the manager's cities into the lineup or onto the bench.
  /// Returns false when the lineup has no open slot for the city.
  Future<bool> setStarting(String city, {required bool starting});

  void dispose();
}

/// One bundled league held in memory. The numbers come from the repository's
/// scorer (see test/game/tool/build-sample-league.mjs). Changes last until
/// the app closes. No network, no account.
class SampleLeagueRepository implements LeagueRepository {
  SampleLeagueRepository(this._league);

  factory SampleLeagueRepository.decode(String source) =>
      SampleLeagueRepository(
        League.fromJson(jsonDecode(source) as Map<String, dynamic>),
      );

  static const asset = 'assets/ui/sample-league.json';

  static Future<SampleLeagueRepository> load([AssetBundle? bundle]) async =>
      SampleLeagueRepository.decode(
        await (bundle ?? rootBundle).loadString(asset),
      );

  League _league;
  final _changes = StreamController<League>.broadcast();

  /// Where a benched starter came from, so Start puts it back.
  final _lastSlot = <String, Slot>{};

  @override
  Stream<League> watch() async* {
    yield _league;
    yield* _changes.stream;
  }

  @override
  Future<bool> setStarting(String name, {required bool starting}) async {
    final team = _league.home;
    final city = team.city(name);
    if (city == null) return false;
    if (city.starting == starting) return true;
    final Slot next;
    if (!starting) {
      _lastSlot[name] = city.slot;
      next = Slot.bench;
    } else {
      final open = team.openSlots.where((slot) => _eligible(city, slot));
      if (open.isEmpty) return false;
      final last = _lastSlot[name];
      next = open.contains(last) ? last! : open.first;
    }
    _league = _league.withHome(team.withCity(city.withSlot(next)));
    _changes.add(_league);
    return true;
  }

  // The scorer gives no points to a city it cannot compare in that slot.
  bool _eligible(RosterCity city, Slot slot) =>
      city.readings[slot]?.points != null;

  @override
  void dispose() => unawaited(_changes.close());
}
