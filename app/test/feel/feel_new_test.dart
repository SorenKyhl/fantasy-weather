// The big score, the title at the first launch and the duel over the live
// globe: the takes, their slots, their starts on elapsed time, and what
// leaves the globe at the end.
import 'package:fantasy_weather/feel/feel_look.dart';
import 'package:fantasy_weather/feel/feel_moment.dart';
import 'package:fantasy_weather/feel/feel_sound.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game/support.dart';
import 'feel_cast_test.dart';

/// Plays [moment] over the globe to its end. The globe's contact of each
/// take the scene waits for comes on its planned time. Gives the elapsed
/// time at which each message with a cue went to the globe, by
/// "action slot cue".
Future<Map<String, int>> play(
  WidgetTester tester,
  FeelMoment moment,
  GlobeCast cast, {
  FeelLook look = FeelLook.play,
}) async {
  final actors = moment.cast(look);
  // Every contact the scene waits for: (scene time, slot, cue).
  final waits = [
    for (final actor in actors) ...[
      if (actor.wait) (actor.hit, actor.slot, actor.cue),
      for (final encore in actor.after)
        if (encore.wait) (encore.at, actor.slot, encore.cue),
    ],
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final seen = <String, int>{};
  for (var ms = 0; ms < moment.length + 700; ms += 10) {
    await tester.pump(const Duration(milliseconds: 10));
    for (final payload in sent) {
      if (payload['cue'] case final String cue) {
        seen.putIfAbsent(
          '${payload['action']} ${payload['slot']} $cue',
          () => ms + 10,
        );
      }
    }
    if (waits.isEmpty) continue;
    final (hit, slot, cue) = waits.first;
    final held = moment.impacts
        .where((impact) => impact.at < hit)
        .fold(0, (sum, impact) => sum + impact.hold);
    if (ms + 10 >= hit + held) {
      final take = FeelMoment.takes[cue]!;
      cast.onHit!(
        contact(cue, (take.hit * 600).round(), take.seconds, slot: slot),
      );
      waits.removeAt(0);
    }
  }
  return seen;
}

/// Leaving the moment clears each of its slots, and sends nothing else.
Future<void> leaves(WidgetTester tester, FeelMoment moment) async {
  sent.clear();
  await tester.pumpWidget(const SizedBox());
  expect(sent.every((payload) => payload['action'] == 'clear'), isTrue);
  expect({
    for (final payload in sent) payload['slot'],
  }, containsAll({for (final actor in moment.cast(FeelLook.play)) actor.slot}));
}

Finder art(CastModel model) => find.byWidgetPredicate(
  (widget) => widget is CastArt && widget.model == model,
);

void main() {
  setUpAll(loadFonts);

  for (final look in [FeelLook.play, FeelLook.poster]) {
    testWidgets('a big score in ${look.letter}: the toy idles on the '
        'stage, the weather comes down on the contact, and it idles '
        'again', (tester) async {
      final cast = fakeCast();
      await open(tester, FeelMoment.bigScore, cast, look: look);
      expect(sent.single, {'action': 'prepare', 'model': 'cityBuffalo'});
      final seen = await play(tester, FeelMoment.bigScore, cast, look: look);
      expect(seen.keys, [
        'place feelHero idleBuffalo',
        'play feelHero bigSnowCity',
        'play feelHero idleBuffalo',
      ]);
      // The idle at 330. The take's contact (0.475 s in) at 1300.
      expect(seen['place feelHero idleBuffalo'], inInclusiveRange(330, 350));
      expect(seen['play feelHero bigSnowCity'], inInclusiveRange(825, 845));
      // After the hit's own hitstop of 100.
      expect(seen['play feelHero idleBuffalo'], inInclusiveRange(2430, 2560));
      // The catalog gives the take its weather: the lab names no prop.
      expect(sent.every((payload) => !payload.containsKey('prop')), isTrue);
      expect(played(Sfx.land), isTrue);
      expect(played(Sfx.turn), isTrue);
      expect(art(CastModel.snowDump), findsNothing);
      expect(tester.takeException(), isNull);
      await leaves(tester, FeelMoment.bigScore);
    });
  }

  test('each weather of a big score has its own take and city', () {
    expect(
      {
        for (final moment in FeelMoment.values)
          if (moment.weather != null)
            moment.name: [
              for (final actor in moment.cast(FeelLook.play)) ...[
                actor.model.name,
                actor.cue,
                for (final encore in actor.after) encore.cue,
              ],
            ],
      },
      {
        'bigScore': [
          'cityBuffalo',
          'idleBuffalo',
          'bigSnowCity',
          'idleBuffalo',
        ],
        'bigRain': [
          'cityNewOrleans',
          'idleNewOrleans',
          'bigRainCity',
          'idleNewOrleans',
        ],
        'bigHeat': ['cityChicago', 'idleChicago', 'bigHeatCity', 'idleChicago'],
        'bigCold': ['cityChicago', 'idleChicago', 'bigColdCity', 'idleChicago'],
      },
    );
  });

  for (final look in [FeelLook.play, FeelLook.poster]) {
    testWidgets('the title in ${look.letter}: the gauge plays titleBeat, '
        'leaves, and the mascot enters 1550 later', (tester) async {
      final cast = fakeCast();
      await open(tester, FeelMoment.titleLaunch, cast, look: look);
      final seen = await play(tester, FeelMoment.titleLaunch, cast, look: look);
      expect(seen.keys, [
        'place feelTitle titleBeat',
        'place feelMascot enter',
      ]);
      // The take's contact is 0.38 s in, at 380: it starts at once.
      expect(seen['place feelTitle titleBeat'], inInclusiveRange(10, 30));
      // The mascot's contact (0.35 s in) at 2400, after a hitstop of 80.
      expect(seen['place feelMascot enter'], inInclusiveRange(2130, 2150));
      final title = placesOf(FeelMomentView.title).first;
      expect(title['model'], 'snowGauge');
      // The anchor of the take: the middle, the foot at 71.5% of the
      // height.
      expect(title['x']! as double, closeTo(0.5, 0.01));
      expect(title['y']! as double, closeTo(0.715, 0.01));
      // The title leaves before the launch: its slot clears in the play.
      expect(
        sent.where(
          (payload) =>
              payload['action'] == 'clear' &&
              payload['slot'] == FeelMomentView.title,
        ),
        isNotEmpty,
      );
      expect(art(CastModel.snowGauge), findsNothing);
      expect(tester.takeException(), isNull);
      await leaves(tester, FeelMoment.titleLaunch);
    });
  }

  testWidgets('the title has no sound when the cap of snow lands', (
    tester,
  ) async {
    expect(
      FeelMoment.titleLaunch.cues.where((cue) => cue.at > 400 && cue.at < 760),
      isEmpty,
    );
  });

  for (final look in [FeelLook.play, FeelLook.poster]) {
    testWidgets('the matchup opens in ${look.letter}: one pair in one '
        'slot, and the stare', (tester) async {
      final cast = fakeCast();
      await open(tester, FeelMoment.duelOpen, cast, look: look);
      final seen = await play(tester, FeelMoment.duelOpen, cast, look: look);
      expect(seen.keys, ['place feelMatch duelStareBear']);
      // The stare's contact (0.41 s in) at 700.
      expect(seen['place feelMatch duelStareBear'], inInclusiveRange(290, 310));
      final pair = placesOf(FeelMomentView.match).first;
      expect(pair['model'], 'bearAvatar');
      expect(pair['prop'], 'yetiAvatar');
      expect(pair['propCue'], 'rivalStareYeti');
      expect(pair['x']! as double, closeTo(0.5, 0.01));
      expect(played(Sfx.stamp), isTrue);
      expect(art(CastModel.bearAvatar), findsNothing);
      expect(art(CastModel.yetiAvatar), findsNothing);
      expect(tester.takeException(), isNull);
      await leaves(tester, FeelMoment.duelOpen);
    });
  }

  for (final (moment, end, rival) in [
    (FeelMoment.duelResult, 'duelFlexBear', 'rivalFlexYeti'),
    (FeelMoment.duelLoss, 'duelSlumpBear', 'rivalSlumpYeti'),
  ]) {
    testWidgets('${moment.name}: the stare, the end of the week and the '
        'handshake are beats of one pair', (tester) async {
      final cast = fakeCast();
      await open(tester, moment, cast);
      final seen = await play(tester, moment, cast);
      expect(seen.keys, [
        'place feelMatch duelStareBear',
        'play feelMatch $end',
        'play feelMatch duelShakeBear',
      ]);
      // Contacts at 450, 2250 and 3830 of the scene. The hitstops before
      // a take hold the scene and not the globe.
      expect(seen['place feelMatch duelStareBear'], inInclusiveRange(40, 60));
      expect(seen['play feelMatch $end'], inInclusiveRange(1740, 1760));
      final held = moment.impacts[0].hold + moment.impacts[1].hold;
      expect(
        seen['play feelMatch duelShakeBear'],
        inInclusiveRange(3350 + held, 3370 + held),
      );
      expect(plays.first['prop'], 'yetiAvatar');
      expect(plays.first['propCue'], rival);
      expect(art(CastModel.bearAvatar), findsNothing);
      expect(tester.takeException(), isNull);
      await leaves(tester, moment);
    });
  }

  test('a loss has no hard sound', () {
    final sounds = {for (final cue in FeelMoment.duelLoss.cues) cue.sfx};
    expect(sounds.contains(Sfx.error), isFalse);
    expect(sounds.contains(Sfx.fanfare), isFalse);
    expect(sounds.contains(Sfx.stamp), isFalse);
  });
}
