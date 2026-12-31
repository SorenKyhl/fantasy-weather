// The lab over the live globe: the 3D mascot's take starts on elapsed
// display time, and the feedback of its hit waits for the globe's own
// contact call, with a fallback so that a moment cannot hang.
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_moment.dart';
import 'package:fantasy_weather/feel/feel_fx.dart';
import 'package:fantasy_weather/feel/feel_parts.dart';
import 'package:fantasy_weather/feel/feel_rewards.dart';
import 'package:fantasy_weather/feel/feel_table.dart';
import 'package:fantasy_weather/feel/feel_sound.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game/support.dart';

/// What the lab sent to the globe, in order.
final sent = <Map<String, Object>>[];

GlobeCast fakeCast() {
  sent.clear();
  return GlobeCast((payload) async => sent.add(payload));
}

Iterable<Map<String, Object>> get places =>
    sent.where((payload) => payload['action'] == 'place');

/// The placements of one slot.
Iterable<Map<String, Object>> placesOf(String slot) =>
    places.where((payload) => payload['slot'] == slot);

/// The takes that started after a model's first one.
Iterable<Map<String, Object>> get plays =>
    sent.where((payload) => payload['action'] == 'play');

/// The contact of a city's drop, on its planned time.
CastHit landed(int city) => contact('drop', 132, 0.6, slot: 'feelCity$city');

/// Opens [moment] in the play table and pumps to the first frame of its
/// play: elapsed time zero.
Future<void> open(
  WidgetTester tester,
  FeelMoment moment,
  GlobeCast? cast, {
  FeelLook look = FeelLook.play,
  bool reduced = false,
  Size size = const Size(420, 912),
  EdgeInsets padding = const EdgeInsets.only(top: 62, bottom: 34),
  bool bare = true,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(size: size, padding: padding),
        child: FeelLabView(
          key: ValueKey((moment, look, reduced, size)),
          first: FeelPage.moment(moment, look: look),
          bare: bare,
          reduced: reduced,
          cast: cast,
        ),
      ),
    ),
  );
  // The still before the play, then the play's first frame.
  await tester.pump(const Duration(milliseconds: 700));
}

/// Pumps frames of 10 ms until [to] milliseconds of elapsed time, from
/// [from].
Future<void> run(WidgetTester tester, int from, int to) async {
  for (var ms = from; ms < to; ms += 10) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

CastHit contact(
  String cue,
  int tick,
  double seconds, {
  bool reduced = false,
  String slot = FeelMomentView.slot,
}) => CastHit.tryParse({
  'slot': slot,
  'cue': cue,
  'index': 0,
  'tick': tick,
  'hit': tick / 600,
  'seconds': seconds,
  'reduced': reduced,
})!;

bool played(Sfx sfx) => FeelSound.played.any((sound) => sound.$2 == sfx);

/// The impact frame: white over the whole scene.
final flash = find.byWidgetPredicate(
  (widget) =>
      widget is ColoredBox &&
      widget.color.a > 0 &&
      widget.color.a < 1 &&
      widget.color.r == 1 &&
      widget.color.g == 1 &&
      widget.color.b == 1,
);

final picture = find.byWidgetPredicate(
  (widget) => widget is CastArt && widget.model == CastModel.mascot,
);

void main() {
  setUpAll(loadFonts);

  test('the takes are the catalog\'s', () {
    final cues =
        (jsonDecode(File('assets/cast/motion-catalog.json').readAsStringSync())
                as Map<String, dynamic>)['cues']
            as Map<String, dynamic>;
    // Every 3D model of a moment plays a take of the catalog, on the rig
    // of that model, in a slot of its own.
    final used = <String>{};
    for (final moment in FeelMoment.values) {
      final cast = moment.cast(FeelLook.play);
      expect({for (final actor in cast) actor.slot}.length, cast.length);
      for (final actor in cast) {
        // A take is on the rig of its model, or on the rig of all cities.
        for (final name in [actor.cue, for (final it in actor.after) it.cue]) {
          final cue = cues[name] as Map<String, dynamic>;
          final take = FeelMoment.takes[name]!;
          expect(
            cue['rig'],
            actor.model.cityId != null && cue['rig'] == 'city'
                ? 'city'
                : actor.model.name,
            reason: name,
          );
          expect(take.hit, cue['hit'], reason: name);
          expect(take.seconds, cue['seconds'], reason: name);
          used.add(name);
        }
        // Only the last of the later takes is a loop.
        for (final (i, it) in actor.after.indexed) {
          expect(
            (cues[it.cue] as Map<String, dynamic>)['loop'],
            i == actor.after.length - 1 && it.cue.startsWith('idle'),
            reason: it.cue,
          );
        }
      }
      // The pictures play in the other looks.
      expect(moment.cast(FeelLook.toy), isEmpty);
      expect(moment.cast(FeelLook.blocks), isEmpty);
    }
    expect(used, FeelMoment.takes.keys.toSet());
    List<(String, String, String)> cast(FeelMoment moment) => [
      for (final actor in moment.cast(FeelLook.play))
        (actor.slot, actor.model.name, actor.cue),
    ];
    expect(cast(FeelMoment.launch), [('feelMascot', 'mascot', 'enter')]);
    expect(cast(FeelMoment.pick), [
      ('feelCity3', 'citySaltLakeCity', 'drop'),
      ('feelMascot', 'mascot', 'pickGreat'),
    ]);
    expect(cast(FeelMoment.lastPick), [
      ('feelCity7', 'cityDenver', 'drop'),
      ('feelMascot', 'mascot', 'cheerBig'),
    ]);
    expect(cast(FeelMoment.eight), [
      ('feelMascot', 'mascot', 'cheerBig'),
      ('feelCity0', 'cityBuffalo', 'drop'),
      ('feelCity1', 'citySeattle', 'drop'),
      ('feelCity2', 'cityPortland', 'drop'),
      ('feelCity3', 'citySaltLakeCity', 'drop'),
      ('feelCity4', 'cityAtlanta', 'drop'),
      ('feelCity5', 'cityBoston', 'drop'),
      ('feelCity6', 'cityMinneapolis', 'drop'),
      ('feelCity7', 'cityDenver', 'drop'),
    ]);
    // A city with a take of its own idles with it.
    String idle(int city) =>
        FeelMoment.eight.cast(FeelLook.play)[city + 1].after.last.cue;
    expect(
      [for (var i = 0; i < 8; i++) idle(i)],
      [
        'idleBuffalo',
        'idleSeattle',
        'idlePortland',
        'idleWobble',
        'idleWobble',
        'idleBoston',
        'idleWobble',
        'idleDenver',
      ],
    );
    expect(cast(FeelMoment.win), [('feelMascot', 'mascot', 'win')]);
    expect(cast(FeelMoment.trophy), [
      ('feelTrophy', 'weekTrophy', 'revealWeek'),
    ]);
    expect(cast(FeelMoment.season), [
      ('feelTrophy', 'seasonTrophy', 'revealSeason'),
      ('feelMascot', 'mascot', 'enter'),
    ]);
    expect(cast(FeelMoment.badges), [
      ('feelBadge0', 'snowBadge', 'revealSnow'),
      ('feelBadge1', 'upsetBadge', 'revealUpset'),
      ('feelBadge2', 'lineupBadge', 'revealLineup'),
    ]);
    expect(cast(FeelMoment.ticket), [
      ('feelTicket', 'inviteTicket', 'showInvite'),
    ]);
    expect(cast(FeelMoment.point), isEmpty);
  });

  testWidgets('the pick places pickGreat at 630 ms of elapsed time', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.pick, cast);
    // The globe draws the mascot: no picture of it, and no opaque space.
    expect(picture, findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == Ink.space,
      ),
      findsNothing,
    );
    await run(tester, 0, 620);
    expect(placesOf(FeelMomentView.slot), isEmpty);
    expect(sent.take(2), [
      {'action': 'prepare', 'model': 'citySaltLakeCity'},
      {'action': 'prepare', 'model': 'mascot'},
    ]);
    await run(tester, 620, 720);
    final places = placesOf(FeelMomentView.slot);
    final place = places.first;
    expect(place['slot'], FeelMomentView.slot);
    expect(place['model'], 'mascot');
    expect(place['cue'], 'pickGreat');
    expect(place['plane'], 'globe');
    // The foot of the 112 point place: right 14, 66 over the bottom
    // inset of 34, on a screen of 420 by 912.
    expect(place['x'], closeTo((420 - 14 - 75) / 420, 0.001));
    expect(place['y'], closeTo((912 - 34 - 66 - 12) / 912, 0.001));
    // No pop: it comes in from a third of its size, in the same place
    // and take, and is whole 50 ms later.
    expect(place['height'], closeTo(112 * 0.34, 0.01));
    expect(places.length, greaterThan(2));
    final heights = [for (final place in places) place['height']! as double];
    expect(heights, [...heights]..sort());
    expect(heights.last, closeTo(112, 0.01));
    for (final next in places) {
      expect({...next}..remove('height'), {...place}..remove('height'));
    }
  });

  testWidgets('the hit of the pick waits for the globe\'s contact', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.pick, cast);
    // The planned contact is at 1070 ms. No call: nothing at 1150.
    await run(tester, 0, 700);
    cast.onHit!(landed(3));
    await run(tester, 700, 1150);
    expect(played(Sfx.sparkle), isFalse);
    cast.onHit!(contact('pickGreat', 264, 1.25));
    expect(played(Sfx.sparkle), isTrue, reason: 'in the call itself');
    await run(tester, 1150, 2400);
    expect(
      FeelSound.played.where((sound) => sound.$2 == Sfx.sparkle).length,
      1,
    );
    // The mascot leaves when its cheer is over: small first, then gone.
    expect(sent.last, {'action': 'clear', 'slot': FeelMomentView.slot});
    expect(
      placesOf(FeelMomentView.slot).last['height']! as double,
      lessThan(60),
    );
  });

  testWidgets('a contact of another slot or cue is not the hit', (
    tester,
  ) async {
    final cast = fakeCast();
    final others = <CastHit>[];
    cast.onHit = others.add;
    await open(tester, FeelMoment.pick, cast);
    await run(tester, 0, 700);
    cast.onHit!(landed(3));
    await run(tester, 700, 1100);
    cast.onHit!(contact('cheerBig', 420, 1));
    expect(played(Sfx.sparkle), isFalse);
    // It goes to the listener that was there before the lab.
    expect(others.single.cue, 'cheerBig');
    // Leaving the moment gives the listener back and clears the slots.
    await tester.pumpWidget(const SizedBox());
    expect(cast.onHit, others.add);
    expect(sent.skip(sent.length - 2), [
      {'action': 'clear', 'slot': FeelMomentView.slot},
      {'action': 'clear', 'slot': 'feelCity3'},
    ]);
  });

  testWidgets('with no contact the hit plays 120 ms late', (tester) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.pick, cast);
    await run(tester, 0, 700);
    cast.onHit!(landed(3));
    await run(tester, 700, 1180);
    expect(played(Sfx.sparkle), isFalse);
    await run(tester, 1180, 1210);
    expect(played(Sfx.sparkle), isTrue);
    // The moment ends: a late contact changes nothing.
    await run(tester, 1210, 2400);
    cast.onHit!(contact('pickGreat', 264, 1.25));
    expect(
      FeelSound.played.where((sound) => sound.$2 == Sfx.sparkle).length,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last pick takes its impact frame from the contact', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.lastPick, cast);
    await run(tester, 0, 700);
    cast.onHit!(landed(7));
    await run(tester, 700, 860);
    expect(placesOf(FeelMomentView.slot), isEmpty);
    await run(tester, 860, 890);
    expect(placesOf(FeelMomentView.slot).first['cue'], 'cheerBig');
    // Planned at 1570 ms. The scene waits: no fanfare, no impact frame.
    await run(tester, 890, 1620);
    expect(played(Sfx.fanfare), isFalse);
    expect(flash, findsNothing);
    cast.onHit!(contact('cheerBig', 420, 1));
    expect(played(Sfx.fanfare), isTrue);
    await tester.pump(const Duration(milliseconds: 10));
    expect(flash, findsOneWidget);
  });

  testWidgets('a contact under Reduce Motion has no impact frame', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.lastPick, cast);
    await run(tester, 0, 700);
    cast.onHit!(landed(7));
    await run(tester, 700, 1560);
    cast.onHit!(contact('cheerBig', 420, 1, reduced: true));
    expect(played(Sfx.fanfare), isTrue);
    for (var ms = 0; ms < 200; ms += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      expect(flash, findsNothing);
    }
  });

  testWidgets('the launch has no still globe under the 3D mascot', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.launch, cast);
    await run(tester, 0, 520);
    // The take starts in the air: its place comes down from over the
    // screen, at its whole size, and no model shows up in one frame.
    expect(places.first['cue'], 'enter');
    await run(tester, 520, 700);
    final feet = [for (final place in places) place['y']! as double];
    expect(feet.length, greaterThan(4));
    expect(feet, [...feet]..sort());
    expect((feet.last - feet.first) * 912, closeTo(370, 12));
    for (final place in places) {
      expect(place['height'], closeTo(270, 0.01));
    }
    expect(find.byType(FeelBackdrop), findsNothing);
    expect(picture, findsNothing);
  });

  testWidgets('Reduce Motion and the other looks keep the picture', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.launch, cast, reduced: true);
    await tester.pump(const Duration(milliseconds: 800));
    expect(picture, findsOneWidget);
    expect(find.byType(FeelBackdrop), findsOneWidget);
    await open(tester, FeelMoment.launch, cast, look: FeelLook.toy);
    await run(tester, 0, 2000);
    expect(picture, findsOneWidget);
    // A moment with no 3D model: nothing goes to the globe.
    await open(tester, FeelMoment.seven, cast);
    await run(tester, 0, 2000);
    expect(places, isEmpty);
    await open(tester, FeelMoment.win, cast, look: FeelLook.toy);
    await run(tester, 0, 2000);
    expect(picture, findsOneWidget);
    expect(places, isEmpty);
  });

  testWidgets('a globe that refuses the model gives the picture back', (
    tester,
  ) async {
    sent.clear();
    final cast = GlobeCast((payload) async {
      sent.add(payload);
      if (payload['action'] == 'place') throw Exception('no model');
    });
    await open(tester, FeelMoment.launch, cast);
    await run(tester, 0, 900);
    expect(picture, findsOneWidget);
    expect(find.byType(FeelBackdrop), findsOneWidget);
    expect(played(Sfx.land), isTrue, reason: 'on the clock');
    expect(tester.takeException(), isNull);
  });

  /// Plays [moment] over the globe to [to] milliseconds. The globe's
  /// contact of each take comes on its planned time. Gives the elapsed
  /// time of the first placement in each slot.
  Future<Map<String, int>> starts(
    WidgetTester tester,
    FeelMoment moment,
    GlobeCast cast,
    int to,
  ) async {
    final first = <String, int>{};
    final pending = [...moment.cast(FeelLook.play)];
    var holds = 0;
    for (var ms = 0; ms < to; ms += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      for (final place in places) {
        first.putIfAbsent(place['slot']! as String, () => ms + 10);
      }
      if (pending.isEmpty) continue;
      final actor = pending.first;
      final before = moment.impacts
          .where((impact) => impact.at < actor.hit)
          .fold(0, (sum, impact) => sum + impact.hold);
      if (ms + 10 >= actor.hit + before + holds) {
        final take = FeelMoment.takes[actor.cue]!;
        cast.onHit!(
          contact(
            actor.cue,
            (take.hit * 600).round(),
            take.seconds,
            slot: actor.slot,
          ),
        );
        pending.removeAt(0);
      }
    }
    return first;
  }

  // Each take starts its own lead before its contact, on elapsed time:
  // the hitstops before it hold the scene and not the globe (lane cast's
  // table).
  for (final (moment, plan) in <(FeelMoment, Map<String, int>)>[
    (FeelMoment.launch, {'feelMascot': 500}),
    (FeelMoment.pick, {'feelCity3': 480, 'feelMascot': 630}),
    (FeelMoment.lastPick, {'feelCity7': 480, 'feelMascot': 870}),
    // The count's rhythm: 110 ms from toy to toy, each 220 ms before
    // its landing. The hitstop of the mascot's landing is before them.
    (
      FeelMoment.eight,
      {
        'feelMascot': 100,
        for (var i = 0; i < 8; i++) 'feelCity$i': 950 + 110 * i,
      },
    ),
    (FeelMoment.win, {'feelMascot': 500}),
    (FeelMoment.trophy, {'feelTrophy': 640}),
    (FeelMoment.season, {'feelTrophy': 1250, 'feelMascot': 3170}),
    (
      FeelMoment.badges,
      {'feelBadge0': 150, 'feelBadge1': 1480, 'feelBadge2': 2810},
    ),
    (FeelMoment.ticket, {'feelTicket': 300}),
  ]) {
    testWidgets('${moment.name}: the takes start on elapsed time', (
      tester,
    ) async {
      final cast = fakeCast();
      await open(tester, moment, cast);
      // No picture of a 3D model, and no opaque space or ground under it.
      for (final actor in moment.cast(FeelLook.play)) {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CastArt &&
                widget.model == actor.model &&
                // A city that is picked has its picture on its card.
                (actor.model.cityId == null || widget.size < 90),
          ),
          findsNothing,
        );
      }
      expect(
        find.byWidgetPredicate(
          (widget) => widget is ColoredBox && widget.color == Ink.space,
        ),
        findsNothing,
      );
      expect(find.byType(FeelBackdrop), findsNothing);
      final first = await starts(tester, moment, cast, moment.length + 400);
      expect(first.keys, plan.keys);
      for (final MapEntry(key: slot, value: at) in plan.entries) {
        expect(first[slot], inInclusiveRange(at, at + 20), reason: slot);
      }
      // A model stays on the screen, and it goes where its place is.
      for (final place in places) {
        expect(place['x']! as double, inInclusiveRange(0.02, 0.98));
        expect(place['y']! as double, inInclusiveRange(0.02, 0.98));
      }
      expect(tester.takeException(), isNull);
      // Leaving the moment clears every slot of it.
      sent.clear();
      await tester.pumpWidget(const SizedBox());
      expect(
        {for (final payload in sent) payload['slot']},
        {
          FeelMomentView.slot,
          for (final actor in moment.cast(FeelLook.play)) actor.slot,
        },
      );
      expect(sent.every((payload) => payload['action'] == 'clear'), isTrue);
    });
  }

  testWidgets('the trophy lands on the globe\'s contact', (tester) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.trophy, cast);
    expect(sent.single, {'action': 'prepare', 'model': 'weekTrophy'});
    // Planned at 1120 ms. The scene waits: no landing, no impact frame.
    await run(tester, 0, 1200);
    expect(places.first['height'], closeTo(262 * 0.34, 0.01));
    expect(places.last['height'], closeTo(262, 0.01));
    expect(played(Sfx.land), isFalse);
    expect(flash, findsNothing);
    cast.onHit!(contact('revealWeek', 288, 1.05, slot: FeelMomentView.trophy));
    expect(played(Sfx.land), isTrue);
    await tester.pump(const Duration(milliseconds: 10));
    expect(flash, findsOneWidget);
  });

  testWidgets('each badge waits for its own contact, then goes to the shelf', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.badges, cast);
    int pops() => FeelSound.played.where((sound) => sound.$2 == Sfx.pop).length;
    await run(tester, 0, 600);
    expect(pops(), 0);
    // The contact of the second badge is not the first one's.
    cast.onHit!(contact('revealUpset', 201, 0.85, slot: 'feelBadge1'));
    expect(pops(), 0);
    cast.onHit!(contact('revealSnow', 225, 0.9, slot: 'feelBadge0'));
    expect(pops(), 1);
    // With no second contact the second hit plays 120 ms late.
    await run(tester, 600, 2400);
    expect(pops(), 2);
    // The first badge is on the shelf: lower, smaller, and still there.
    final snow = places.where((place) => place['slot'] == 'feelBadge0');
    expect(snow.last['y']! as double, greaterThan(0.85));
    expect(snow.last['height'], closeTo(44, 0.01));
    expect(sent.where((payload) => payload['action'] == 'clear'), isEmpty);
  });

  testWidgets('the ticket has its code only while it lies still', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.ticket, cast);
    // The keys of the code on the ticket: in its text box, six cells of
    // 8% of the ticket's square.
    final small = find.byWidgetPredicate(
      (widget) =>
          widget is Text && widget.style?.fontSize == 260 / 0.874 * 0.066,
    );
    double shown() => tester
        .widget<Opacity>(
          find.ancestor(of: small.first, matching: find.byType(Opacity)).last,
        )
        .opacity;
    await run(tester, 0, 760);
    cast.onHit!(contact('showInvite', 270, 0.9, slot: FeelMomentView.ticket));
    await run(tester, 760, 2400);
    expect(small, findsNWidgets(6));
    expect(shown(), 1);
    final box = tester.getRect(small.first).center;
    final square = 260 / 0.874;
    expect(box.dx, closeTo(210 + (0.16 + 0.04 - 0.5) * square, 1));
    final still = places.last;
    // It lifts at 2850 of the scene, 2910 elapsed: no code from there.
    await run(tester, 2400, 2930);
    expect(shown(), 0);
    expect(places.last['y']! as double, lessThan(still['y']! as double));
    // It goes off small, and then it is gone.
    await run(tester, 2930, 3600);
    expect(places.last['height']! as double, lessThan(30));
    expect(sent.last, {'action': 'clear', 'slot': FeelMomentView.ticket});
  });

  for (final look in FeelLook.all) {
    testWidgets('look ${look.letter}: the ticket\'s picture stays under the '
        'league\'s name', (tester) async {
      await open(tester, FeelMoment.ticket, null, look: look);
      final art = find.byWidgetPredicate(
        (widget) => widget is CastArt && widget.model == CastModel.inviteTicket,
      );
      final name = tester.getRect(find.text('FORECASTERS').last).bottom;
      var seen = 0;
      for (var ms = 0; ms < 3700; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        if (art.evaluate().isEmpty) continue;
        seen++;
        // The ticket in its picture: 94% of the square wide, 54% high.
        final box = tester.renderObject<RenderBox>(art);
        for (final corner in const [
          Alignment(-0.94, -0.54),
          Alignment(0.94, -0.54),
          Alignment(-0.94, 0.54),
          Alignment(0.94, 0.54),
        ]) {
          final at = box.localToGlobal(corner.alongSize(box.size));
          // A corner that is off the screen crosses nothing.
          if (at.dx < 0 || at.dx > 420) continue;
          expect(at.dy, greaterThan(name), reason: '$ms ms');
        }
      }
      expect(seen, greaterThan(250));
    });
  }
  // ---- The cities' 3D toys ------------------------------------------------

  /// The pictures of cities' toys of [size].
  Finder toys(double size) => find.byWidgetPredicate(
    (widget) =>
        widget is CastArt && widget.model.cityId != null && widget.size == size,
  );

  testWidgets('the pick drops the city\'s 3D toy into a window of the tray', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.pick, cast);
    await run(tester, 0, 470);
    expect(placesOf('feelCity3'), isEmpty);
    // The tray has three pictures, and none where the model comes.
    expect(toys(36), findsNWidgets(3));
    await run(tester, 470, 560);
    final first = placesOf('feelCity3').first;
    expect(first['model'], 'citySaltLakeCity');
    expect(first['cue'], 'drop');
    expect(first['plane'], 'globe');
    // The foot of the fourth place of the tray: 46 under the tray's top,
    // which is 64 under the top inset of 62.
    expect(first['x'], closeTo((44.9 + 3 * (420 - 89.8) / 7) / 420, 0.001));
    expect(first['y'], closeTo((62 + 64 + 46) / 912, 0.001));
    // No pop: from a third of its size to 56 points, which a model needs
    // to be read (the pictures of 36 points are drawn for their size).
    expect(first['height'], closeTo(56 * 0.34, 0.01));
    expect(placesOf('feelCity3').last['height'], closeTo(56, 0.01));
    // A window in the tray, open: nothing of the interface is over it.
    expect(find.byType(FeelWindows), findsOneWidget);
    final window =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(FeelWindows),
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is CustomPaint &&
                          widget.foregroundPainter is FeelWindowPainter,
                    ),
                  ),
                )
                .foregroundPainter!
            as FeelWindowPainter;
    expect(window.open, 1);
    final spot = tester.getRect(find.byType(FeelSpot).first);
    final tray = tester.getRect(find.byType(FeelWindows));
    final hole = window.place(tray.size).outerRect.shift(tray.topLeft);
    expect(hole.left, lessThan(spot.left + 2));
    expect(hole.right, greaterThan(spot.right - 2));
    expect(hole.top, lessThan(tray.top));
    expect(hole.bottom, closeTo(spot.bottom, 0.5));
    // Its landing is the globe's: no sound and no impact frame before.
    await run(tester, 560, 760);
    expect(played(Sfx.land), isFalse);
    expect(flash, findsNothing);
    cast.onHit!(landed(3));
    expect(played(Sfx.land), isTrue);
    await tester.pump(const Duration(milliseconds: 10));
    expect(flash, findsOneWidget);
    // Still three pictures: the model is the fourth toy. Then it idles.
    expect(toys(36), findsNWidgets(3));
    expect(plays, isEmpty);
    await run(tester, 770, 1130);
    cast.onHit!(contact('pickGreat', 264, 1.25));
    await run(tester, 1130, 1400);
    expect(plays.single, {
      'action': 'play',
      'slot': 'feelCity3',
      'clip': 'cheer',
      'cue': 'idleWobble',
    });
    // It stays to the end, in its place and at its size.
    await run(tester, 1400, 2300);
    expect(placesOf('feelCity3').last['height'], closeTo(56, 0.01));
    expect(
      sent.where((payload) => payload['slot'] == 'feelCity3').last['action'],
      isNot('clear'),
    );
  });

  testWidgets('with no cast the pick and the eight cities are pictures', (
    tester,
  ) async {
    await open(tester, FeelMoment.pick, null);
    await run(tester, 0, 1200);
    expect(find.byType(FeelWindows), findsNothing);
    expect(toys(36), findsNWidgets(4));
    await open(tester, FeelMoment.eight, null);
    await run(tester, 0, 2400);
    expect(find.byType(FeelWindows), findsNothing);
    expect(toys(62), findsNWidgets(8));
    expect(picture, findsOneWidget);
    // Reduce Motion: the pictures, also with the cast.
    final cast = fakeCast();
    await open(tester, FeelMoment.eight, cast, reduced: true);
    await tester.pump(const Duration(milliseconds: 800));
    expect(toys(62), findsNWidgets(8));
    expect(places, isEmpty);
  });

  testWidgets('the last pick hops, scores and idles in its own slot', (
    tester,
  ) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.lastPick, cast);
    await run(tester, 0, 700);
    cast.onHit!(landed(7));
    // The seven pictures hop in the wave, and the model as the eighth.
    expect(toys(36), findsNWidgets(7));
    await run(tester, 700, 1570);
    cast.onHit!(contact('cheerBig', 420, 1));
    await run(tester, 1570, 3000);
    expect(
      [for (final play in plays) (play['slot'], play['cue'])],
      [
        ('feelCity7', 'lineUp'),
        ('feelCity7', 'scoredDenver'),
        ('feelCity7', 'idleDenver'),
      ],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the eight toys land one by one in windows of the case, hop '
      'in a wave and idle', (tester) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.eight, cast);
    // No picture of a toy or of the mascot, and a window for each toy.
    expect(toys(62), findsNothing);
    expect(picture, findsNothing);
    expect(tester.widget<FeelCase>(find.byType(FeelCase)).open, isTrue);
    expect(
      find.descendant(
        of: find.byType(FeelWindows),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.foregroundPainter is FeelWindowPainter,
        ),
      ),
      findsNWidgets(8),
    );
    final started = <(String, String), int>{};
    void note(int ms) {
      for (final play in plays) {
        started.putIfAbsent((
          play['slot']! as String,
          play['cue']! as String,
        ), () => ms);
      }
    }

    await run(tester, 0, 800);
    cast.onHit!(contact('cheerBig', 420, 1));
    // The count waits for each landing: with no contact of the first toy
    // it stays at 0, past the planned time of 1170 ms.
    await run(tester, 800, 1250);
    expect(find.text('0 CITIES.'), findsWidgets);
    cast.onHit!(landed(0));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('1 CITY.'), findsWidgets);
    // The others land on their planned times, 80 ms later all.
    var ms = 1260;
    for (var i = 1; i < 8; i++) {
      final at = 1170 + 110 * i + 80;
      for (; ms < at; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        note(ms + 10);
      }
      expect(played(Sfx.fanfare), isFalse);
      cast.onHit!(landed(i));
    }
    // The eighth landing is the hit.
    expect(played(Sfx.fanfare), isTrue);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('8 CITIES.'), findsWidgets);
    expect(flash, findsOneWidget);
    for (ms += 10; ms < 3700; ms += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      note(ms + 10);
    }
    // Each model is in its window, at 62 points.
    for (var i = 0; i < 8; i++) {
      final last = placesOf('feelCity$i').last;
      expect(last['height'], closeTo(62, 0.01));
      expect(last['x'], closeTo((i % 4 * 2 + 1) / 8, 0.12));
    }
    // The wave: 60 ms from city to city, after the last landing.
    final wave = [
      for (var i = 0; i < 8; i++) started[('feelCity$i', 'lineUp')]!,
    ];
    for (var i = 1; i < 8; i++) {
      expect(wave[i] - wave[i - 1], inInclusiveRange(50, 70));
    }
    expect(wave.first, greaterThan(1170 + 770 + 80));
    // Then each idles, with its own take where it has one.
    expect(started.keys.where((key) => key.$2.startsWith('idle')).toSet(), {
      ('feelCity0', 'idleBuffalo'),
      ('feelCity1', 'idleSeattle'),
      ('feelCity2', 'idlePortland'),
      ('feelCity3', 'idleWobble'),
      ('feelCity4', 'idleWobble'),
      ('feelCity5', 'idleBoston'),
      ('feelCity6', 'idleWobble'),
      ('feelCity7', 'idleDenver'),
    });
    // The mascot jumps again, to land with the eighth toy.
    expect(started[(FeelMomentView.slot, 'cheerBig')], isNotNull);
    expect(sent.where((payload) => payload['action'] == 'clear'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a late globe makes the next takes start sooner', (tester) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.eight, cast);
    // The mascot's contact comes 50 ms late: the scene is 50 ms late, and
    // the first toy starts on its planned 950 ms and not at 1000.
    await run(tester, 0, 850);
    cast.onHit!(contact('cheerBig', 420, 1));
    await run(tester, 850, 940);
    expect(placesOf('feelCity0'), isEmpty);
    await run(tester, 940, 970);
    expect(placesOf('feelCity0'), isNotEmpty);
  });

  // ---- The week's trophy and the week's result ----------------------------

  for (final look in FeelLook.all) {
    for (final (size, padding) in const [
      (Size(420, 912), EdgeInsets.only(top: 62, bottom: 34)),
      (Size(420, 912), EdgeInsets.only(top: 173, bottom: 34)),
      (Size(375, 667), EdgeInsets.only(top: 20)),
    ]) {
      testWidgets('look ${look.letter}: the week\'s trophy stays under the '
          'week\'s result, ${size.height.round()} high under '
          '${padding.top.round()}', (tester) async {
        await open(
          tester,
          FeelMoment.trophy,
          null,
          look: look,
          size: size,
          padding: padding,
        );
        final art = find.byWidgetPredicate(
          (widget) => widget is CastArt && widget.model == CastModel.weekTrophy,
        );
        final result = tester.getRect(find.text('106.9 to 104.6')).bottom;
        var seen = 0;
        var highest = double.infinity;
        for (var ms = 0; ms < 3400; ms += 10) {
          await tester.pump(const Duration(milliseconds: 10));
          if (art.evaluate().isEmpty) continue;
          seen++;
          // The whole square of the picture, with its squash and its jump.
          final box = tester.renderObject<RenderBox>(art);
          final top = box.localToGlobal(box.size.topCenter(Offset.zero)).dy;
          highest = highest < top ? highest : top;
          expect(top, greaterThan(result), reason: '$ms ms');
        }
        expect(seen, greaterThan(300));
        // It does jump: a third of its size over its place.
        final rest = tester
            .renderObject<RenderBox>(art)
            .localToGlobal(Offset.zero)
            .dy;
        final tall = tester.getSize(art).height;
        final scale = tester.getRect(art).height / tall;
        expect(rest - highest, closeTo(tall * trophyReach * scale, 3));
      });
    }
  }

  testWidgets('the 3D trophy has the room of its jump under the result', (
    tester,
  ) async {
    for (final (size, padding) in const [
      (Size(420, 912), EdgeInsets.only(top: 62, bottom: 34)),
      // In the lab's door, under the shell's "Back to the game" button.
      (Size(420, 912), EdgeInsets.only(top: 173, bottom: 34)),
      (Size(375, 667), EdgeInsets.only(top: 20)),
    ]) {
      final cast = fakeCast();
      await open(tester, FeelMoment.trophy, cast, size: size, padding: padding);
      final result = tester.getRect(find.text('106.9 to 104.6')).bottom;
      for (var ms = 0; ms < 3400; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        // The model's top at the top of its jump: [trophyReach] of its
        // size over its place, as the films of the clip show.
        final spot = tester.getRect(find.byType(FeelSpot));
        expect(
          spot.top - trophyReach * spot.height,
          greaterThan(result),
          reason: '$size $padding $ms ms',
        );
        // And the headline and the button stay under the stand.
        expect(spot.bottom, lessThan(size.height * 0.75));
      }
      expect(tester.takeException(), isNull);
    }
  });

  // ---- The ticket's screen has no empty band ------------------------------

  for (final look in FeelLook.all) {
    testWidgets('look ${look.letter}: the ticket\'s code stands on the sheet, '
        'at 912, 800 and 667 points', (tester) async {
      for (final (size, padding, bare, live) in const [
        (Size(420, 912), EdgeInsets.only(top: 62, bottom: 34), true, false),
        (Size(420, 912), EdgeInsets.only(top: 62, bottom: 34), true, true),
        (Size(420, 912), EdgeInsets.only(top: 173, bottom: 34), false, true),
        (Size(360, 800), EdgeInsets.only(top: 28, bottom: 48), false, false),
        (Size(375, 667), EdgeInsets.only(top: 20), false, false),
        (Size(375, 667), EdgeInsets.only(top: 20), false, true),
      ]) {
        final cast = live ? fakeCast() : null;
        await open(
          tester,
          FeelMoment.ticket,
          cast,
          look: look,
          size: size,
          padding: padding,
          bare: bare,
        );
        await run(tester, 0, 760);
        cast?.onHit!(
          contact('showInvite', 270, 0.9, slot: FeelMomentView.ticket),
        );
        await run(tester, 760, 2600);
        final reason = '$size $padding live $live';
        // A large key of the code, the sheet, the label and the name.
        final key = tester.getRect(
          find
              .ancestor(
                of: find.byWidgetPredicate(
                  (widget) =>
                      widget is Text &&
                      widget.data == 'K' &&
                      widget.style?.fontSize == 48,
                ),
                matching: find.byType(FeelPanel),
              )
              .first,
        );
        final sheet = tester.getRect(
          find.byWidgetPredicate(
            (widget) => widget is FeelPanel && widget.sheet,
          ),
        );
        final name = tester.getRect(find.text('FORECASTERS').last);
        final label = tester.getRect(find.text('INVITE CODE').last);
        final line = tester.getRect(find.text('HAND IT TO A FRIEND.').last);
        // One step of air under the keys, and not a band: a third of a
        // key's height at most.
        final air = sheet.top - key.bottom;
        expect(air, greaterThan(key.height * 0.2), reason: reason);
        expect(air, lessThan(key.height * 0.34), reason: reason);
        expect(key.top - label.bottom, lessThan(key.height * 0.2));
        expect(line.top - sheet.top, lessThan(key.height * 0.5));
        // The air of the screen is over the ticket, where it flies: and
        // that is less than a third of the page.
        final page = size.height - padding.vertical - (bare ? 0 : 44);
        expect(label.top - name.bottom, lessThan(page * 0.52), reason: reason);
        expect(tester.takeException(), isNull, reason: reason);
      }
    });
  }
}
