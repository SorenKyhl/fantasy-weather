import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Size;

import '../globe/cast.dart';
import '../globe/city.dart';
import 'design/design.dart';

/// One actor of a moment: its model, the take it plays, and where it
/// stands.
class MomentActor {
  const MomentActor({
    required this.slot,
    required this.model,
    required this.cue,
    required this.stand,
    this.prop,
    this.wait = Duration.zero,
    this.rests = false,
  });

  /// True for a city toy that stands large: when its take is over it
  /// goes on with its idle, its own where the cast has one.
  final bool rests;

  /// How long after the moment starts this actor comes.
  final Duration wait;

  final String slot;
  final CastModel model;
  final String cue;

  /// Where it stands, by the width of the screen.
  final Stand Function(double width) stand;

  /// A second model that plays with the first: the stamp, the snow puff.
  final ({String prop, String cue})? prop;
}

/// A big moment of the person's own: what plays, what the headline says,
/// and how long it may hold the screen.
class Moment {
  const Moment(
    this.name,
    this.lines,
    this.actors,
    this.most, {
    this.about = const {},
    this.top = Cues.centreTop,
  });

  /// The highest point that its actors reach on a screen: the headline
  /// ends over it.
  final double Function(Size screen) top;

  /// What the game asked for and why, for the record: the city and the
  /// strength of a pick. What the cast played is the globe's own record.
  final Map<String, Object> about;

  /// Its name in the record: `pick`, `your_turn`, `league_created`.
  final String name;
  final List<String> lines;
  final List<MomentActor> actors;
  final Duration most;

  /// The league has its stamp.
  factory Moment.leagueCreated(String league) => Moment(
    'league_created',
    [league, 'is open.'],
    const [
      MomentActor(
        slot: 'hero',
        model: CastModel.mascot,
        cue: Cues.stamp,
        stand: Cues.centre,
        prop: Cues.stampProp,
      ),
    ],
    Cues.stampFor,
    top: Cues.stampTop,
  );

  /// The person chose a character.
  static Moment? character(String model) {
    final found = CastModel.values.where((m) => m.name == model).firstOrNull;
    return found == null
        ? null
        : Moment('character_picked', const [], [
            MomentActor(
              slot: 'hero',
              model: found,
              cue: Cues.picked(model),
              stand: Cues.centre,
            ),
          ], Cues.shortFor);
  }

  /// A friend took a seat in the lobby: their character arrives.
  static Moment? friend(String name, String model) {
    final found = CastModel.values.where((m) => m.name == model).firstOrNull;
    return found == null
        ? null
        : Moment(
            'friend_arrived',
            [name, 'is in.'],
            [
              MomentActor(
                slot: 'hero',
                model: found,
                cue: Cues.arrive(model),
                stand: Cues.centre,
              ),
            ],
            Cues.shortFor,
          );
  }

  /// The turn came to the person.
  factory Moment.yourTurn() => const Moment(
    'your_turn',
    ['Your turn'],
    [
      MomentActor(
        slot: 'hero',
        model: CastModel.mascot,
        cue: Cues.yourTurn,
        stand: Cues.centre,
      ),
    ],
    Cues.turnFor,
  );

  /// The person's pick: the city's toy drops, and the mascot answers by
  /// how strong the pick is.
  factory Moment.pick(String city, String strength) => Moment(
    'pick',
    [city],
    [
      MomentActor(
        slot: 'hero',
        model: CastModel.mascot,
        cue: Cues.pick(strength),
        stand: Cues.answer,
        wait: Cues.answerAfter(strength),
      ),
      if (CastModel.forCity(cityId(city)) case final toy?)
        MomentActor(
          slot: 'toy',
          model: toy,
          cue: Cues.drop,
          stand: Cues.toy,
          prop: Cues.puff,
          rests: true,
        ),
    ],
    Cues.pickFor(strength),
    about: {'city': city, 'strength': strength},
    top: Cues.dropTop,
  );

  /// A change of the seven that count: one city sits out, one comes in.
  static Moment? lineup(String out, String back) {
    final a = CastModel.forCity(cityId(out));
    final b = CastModel.forCity(cityId(back));
    if (a == null || b == null) return null;
    return Moment(
      'lineup_changed',
      const [],
      [
        MomentActor(slot: 'toy', model: a, cue: Cues.sitOut, stand: Cues.bench),
        MomentActor(slot: 'toy2', model: b, cue: Cues.backIn, stand: Cues.toy),
      ],
      Cues.shortFor,
      about: {'city': out, 'other_city': back},
    );
  }
}

/// Plays the moments of the cast, one at a time. A moment takes the screen
/// only when the globe can show it well: it is ready, it draws, the phone
/// plays motion, and the cast can play an authored take. In every other
/// case the page keeps the screen, and only the record says that a moment
/// came. A touch ends a moment at once.
///
/// It owns the cast's contacts too: each one gives its haptic here, on the
/// frame that shows it, and its record. No haptic comes from a timer, and
/// none from a contact of a take that does not play now: one that comes
/// late, after its moment ended, is only in the record.
class MomentDirector extends ChangeNotifier {
  MomentDirector({required this.cues});

  /// True where the cast can play an authored take (iOS today).
  final bool cues;

  /// The globe's cast, when the globe is ready. Null before.
  GlobeCast? get cast => _cast;
  GlobeCast? _cast;
  set cast(GlobeCast? next) {
    if (identical(next, _cast)) return;
    _cast = next;
    next?.onHit = hit;
  }

  /// Called when a moment takes the screen, before its actors come: the
  /// app turns the globe to its home view, so a toy lands over its own
  /// country.
  VoidCallback? onStage;

  /// The width of the screen in points: the actors stand by it.
  double width = 390;

  /// The names of the takes in the build (the motion catalog's keys).
  /// Empty until the app has read them: then no toy goes on to an idle.
  Set<String> catalog = const {};

  /// The phone asks for less motion.
  bool reduced = false;

  /// The globe lost its renderer and has not drawn again yet.
  bool recovering = false;

  /// The moment that has the screen now.
  Moment? now;

  final _time = Stopwatch();
  Timer? _ends;
  final _comes = <Timer>[];
  int _hits = 0;

  // The moment that ended last, and the clock since: a late contact says
  // how late it is.
  String? _last;
  final _since = Stopwatch();

  /// Why no stage can play now, or null when it can.
  String? get _held => !cues
      ? 'no_cues'
      : _cast == null
      ? 'globe_not_ready'
      : recovering
      ? 'globe_recovering'
      : reduced
      ? 'reduce_motion'
      : null;

  /// Plays [moment], in place of the one that plays now.
  void play(Moment? moment) {
    if (moment == null) return;
    if (now != null) _finish('replaced');
    final held = _held;
    if (held != null || moment.actors.isEmpty) {
      Telemetry.event('client.moment.finished', {
        'moment': moment.name,
        'shown': false,
        'why': held ?? 'no_model',
      });
      return;
    }
    now = moment;
    onStage?.call();
    _hits = 0;
    _time
      ..reset()
      ..start();
    Telemetry.event('client.moment.started', {
      'moment': moment.name,
      'cue': moment.actors.first.cue,
      'staged': true,
      ...moment.about,
    });
    notifyListeners();
    for (final actor in moment.actors) {
      _comes.add(Timer(actor.wait, () => _place(actor)));
    }
    _ends = Timer(moment.most, () => _finish('ended'));
  }

  void _place(MomentActor actor) {
    final cast = _cast;
    if (cast == null) return _finish('failed');
    final at = actor.stand(width);
    // A toy that stands large goes on with its idle when it has landed.
    final idle = actor.rests ? Cues.idle(actor.model.name, catalog) : null;
    if (idle != null) {
      _comes.add(
        Timer(Cues.dropFor, () {
          unawaited(
            cast
                .play(CastClip.wave, slot: actor.slot, cue: idle)
                .catchError((Object _) {}),
          );
        }),
      );
    }
    unawaited(
      cast
          .place(
            slot: actor.slot,
            model: actor.model,
            cue: actor.cue,
            prop: actor.prop?.prop,
            propCue: actor.prop?.cue,
            anchor: CastAnchor.card(x: at.x, y: at.y, height: at.height),
          )
          // The model cannot show: the page comes back.
          .catchError((Object _) => _finish('failed')),
    );
  }

  DateTime? _lineupAt;
  Timer? _lineupWaits;

  /// A change of the seven that count. When two come close together only
  /// the last one plays: the first plays at once, and one that comes
  /// within [Cues.lineupApart] of it waits for that time to pass, in
  /// place of any that waited before it.
  void lineup(Moment? moment) {
    if (moment == null) return;
    final last = _lineupAt;
    final now = DateTime.now();
    final since = last == null ? Cues.lineupApart : now.difference(last);
    _lineupWaits?.cancel();
    if (since >= Cues.lineupApart) {
      _lineupAt = now;
      return play(moment);
    }
    _lineupWaits = Timer(Cues.lineupApart - since, () {
      _lineupAt = DateTime.now();
      play(moment);
    });
  }

  /// A touch: the page is back at once.
  void skip() => _finish('skipped');

  void _finish(String how) {
    final moment = now;
    if (moment == null) return;
    _ends?.cancel();
    for (final timer in _comes) {
      timer.cancel();
    }
    _comes.clear();
    now = null;
    _time.stop();
    _last = moment.name;
    _since
      ..reset()
      ..start();
    for (final actor in moment.actors) {
      unawaited(_cast?.clear(slot: actor.slot).catchError((Object _) {}));
    }
    Telemetry.event('client.moment.finished', {
      'moment': moment.name,
      'shown': true,
      'how': how,
      'ms': _time.elapsedMilliseconds,
      'hits': _hits,
    });
    notifyListeners();
  }

  /// A take made its contact on this frame: the haptic, and the record.
  /// Under Reduce Motion the take is a still, and the contact is quiet.
  ///
  /// The haptic is only for a take that plays now: an actor of the moment
  /// that has the screen, or a take that a page plays in place ([Takes]).
  /// A contact of no such take came late (its moment ended, a touch
  /// skipped it, its slot was cleared): no haptic, and the record says so.
  void hit(CastHit hit) {
    final staged =
        now?.actors.any(
          (actor) =>
              actor.slot == hit.slot &&
              (actor.cue == hit.cue ||
                  actor.rests &&
                      Cues.idle(actor.model.name, catalog) == hit.cue),
        ) ??
        false;
    final inPlace = !staged && Takes.plays(hit.slot, hit.cue);
    final matched = staged || inPlace;
    if (staged) _hits++;
    if (matched && !hit.reduced) Haptics.play(Cues.feel(hit.cue));
    Telemetry.event('client.moment.hit', {
      'cue': hit.cue,
      'slot': hit.slot,
      'index': hit.index,
      'ms': (hit.hit * Duration.millisecondsPerSecond).round(),
      'reduced': hit.reduced,
      'matched': matched,
      if (staged) 'moment': now!.name else if (inPlace) 'moment': hit.cue,
      if (!matched && _last != null) ...{
        'after': _last!,
        'after_ms': _since.elapsedMilliseconds,
      },
    });
  }

  @override
  void dispose() {
    _ends?.cancel();
    _lineupWaits?.cancel();
    _cast?.onHit = null;
    super.dispose();
  }
}
