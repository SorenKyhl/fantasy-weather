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

CastHit contact(String cue, int tick, double seconds, {bool reduced = false}) =>
    CastHit.tryParse({
      'slot': FeelMomentView.slot,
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
    for (final MapEntry(key: name, value: take) in FeelMoment.takes.entries) {
      final cue = cues[name] as Map<String, dynamic>;
      expect(cue['rig'], 'mascot', reason: name);
      expect(take.hit, cue['hit'], reason: name);
      expect(take.seconds, cue['seconds'], reason: name);
    }
    // Every moment with a 3D mascot names a take of the catalog.
    expect(FeelMoment.pick.mascotTake(FeelLook.play)?.cast, 'pickGreat');
    expect(FeelMoment.lastPick.mascotTake(FeelLook.play)?.cast, 'cheerBig');
    expect(FeelMoment.launch.mascotTake(FeelLook.play)?.cast, 'enter');
    expect(FeelMoment.win.mascotTake(FeelLook.play), isNull);
    expect(FeelMoment.pick.mascotTake(FeelLook.toy), isNull);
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
    await run(tester, 620, 650);
    final place = places.single;
    expect(place['slot'], FeelMomentView.slot);
    expect(place['model'], 'mascot');
    expect(place['cue'], 'pickGreat');
    expect(place['plane'], 'globe');
    // The foot of the 112 point place: right 14, 66 over the bottom
    // inset of 34, on a screen of 420 by 912.
    expect(place['height'], closeTo(112, 0.01));
    expect(place['x'], closeTo((420 - 14 - 75) / 420, 0.001));
    expect(place['y'], closeTo((912 - 34 - 66 - 12) / 912, 0.001));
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
    // The mascot leaves when its cheer is over.
    expect(sent.last, {'action': 'clear', 'slot': FeelMomentView.slot});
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
    expect(places.single['cue'], 'cheerBig');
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
    expect(places.single['cue'], 'enter');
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
    // A moment whose mascot is not free over the globe: the picture.
    await open(tester, FeelMoment.win, cast);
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
}
