// The lab over the live globe: the 3D mascot's take starts on elapsed
// display time, and the feedback of its hit waits for the globe's own
// contact call, with a fallback so that a moment cannot hang.
import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_menu.dart';
import 'package:fantasy_weather/feel/feel_moment.dart';
import 'package:fantasy_weather/feel/feel_parts.dart';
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

/// Opens [moment] in the play table and pumps to the first frame of its
/// play: elapsed time zero.
Future<void> open(
  WidgetTester tester,
  FeelMoment moment,
  GlobeCast? cast, {
  FeelLook look = FeelLook.play,
  bool reduced = false,
}) async {
  tester.view
    ..physicalSize = const Size(1260, 2736)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(420, 912),
          padding: EdgeInsets.only(top: 62, bottom: 34),
        ),
        child: FeelLabView(
          key: ValueKey((moment, look, reduced)),
          first: FeelPage.moment(moment, look: look),
          bare: true,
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
        final cue = cues[actor.cue] as Map<String, dynamic>;
        final take = FeelMoment.takes[actor.cue]!;
        expect(cue['rig'], actor.model.name, reason: actor.cue);
        expect(take.hit, cue['hit'], reason: actor.cue);
        expect(take.seconds, cue['seconds'], reason: actor.cue);
        used.add(actor.cue);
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
    expect(cast(FeelMoment.pick), [('feelMascot', 'mascot', 'pickGreat')]);
    expect(cast(FeelMoment.lastPick), [('feelMascot', 'mascot', 'cheerBig')]);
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
    expect(places, isEmpty);
    expect(sent.single, {'action': 'prepare', 'model': 'mascot'});
    await run(tester, 620, 720);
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
    await run(tester, 0, 1150);
    expect(played(Sfx.land), isTrue, reason: 'the toy lands on the clock');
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
    expect(places.last['height']! as double, lessThan(60));
  });

  testWidgets('a contact of another slot or cue is not the hit', (
    tester,
  ) async {
    final cast = fakeCast();
    final others = <CastHit>[];
    cast.onHit = others.add;
    await open(tester, FeelMoment.pick, cast);
    await run(tester, 0, 1100);
    cast.onHit!(contact('cheerBig', 420, 1));
    expect(played(Sfx.sparkle), isFalse);
    // It goes to the listener that was there before the lab.
    expect(others.single.cue, 'cheerBig');
    // Leaving the moment gives the listener back and clears the slot.
    await tester.pumpWidget(const SizedBox());
    expect(cast.onHit, others.add);
    expect(sent.last, {'action': 'clear', 'slot': FeelMomentView.slot});
  });

  testWidgets('with no contact the hit plays 120 ms late', (tester) async {
    final cast = fakeCast();
    await open(tester, FeelMoment.pick, cast);
    await run(tester, 0, 1180);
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
    await run(tester, 0, 860);
    expect(places, isEmpty);
    await run(tester, 860, 890);
    expect(places.first['cue'], 'cheerBig');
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
    await run(tester, 0, 1560);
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
    await open(tester, FeelMoment.eight, cast);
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
    (FeelMoment.pick, {'feelMascot': 630}),
    (FeelMoment.lastPick, {'feelMascot': 870}),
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
            (widget) => widget is CastArt && widget.model == actor.model,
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
}
