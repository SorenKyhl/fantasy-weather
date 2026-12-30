import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/league_page.dart';
import 'package:fantasy_weather/game/repository.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_distortion_waves/flutter_distortion_waves.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The sample league with last week's two scores replaced.
SampleLeagueRepository _league({
  double? mine,
  double? theirs,
  SeenResults? seen,
}) {
  final json = jsonDecode(
    File('assets/ui/sample-league.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final last = json['lastWeek'] as Map<String, dynamic>;
  if (mine != null) last['score'] = mine;
  if (theirs != null) last['against'] = theirs;
  return SampleLeagueRepository(json, state: 'monday', seen: seen);
}

void main() {
  setUpAll(loadFonts);

  late GameController game;

  /// The result page alone, as the shell shows it on Monday morning.
  Future<void> open(
    WidgetTester tester,
    SampleLeagueRepository repository, {
    bool reduceMotion = false,
  }) async {
    usePhone(tester);
    game = GameController(repository: repository, globe: FakeGlobe());
    addTearDown(game.dispose);
    await tester.pump();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            disableAnimations: reduceMotion,
          ),
          child: ResultPage(
            key: UniqueKey(),
            game: game,
            padding: const EdgeInsets.only(top: 47, bottom: 34),
          ),
        ),
      ),
    );
    // The frame after the first: the shader is ready and the word has come.
    await tester.pump();
    await tester.pump();
  }

  bool running() => SchedulerBinding.instance.transientCallbackCount > 0;

  testWidgets('the first view of a win gets one wave, of 684 ms', (
    tester,
  ) async {
    final repository = _league();
    await open(tester, repository);
    expect(find.text('You won.'), findsOneWidget);
    expect(running(), isTrue);
    expect(WaveReveal.time, const Duration(milliseconds: 684));
    await tester.pump(const Duration(milliseconds: 600));
    expect(running(), isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(running(), isFalse);

    // The same result again: nothing moves.
    await open(tester, repository);
    expect(find.text('You won.'), findsOneWidget);
    expect(running(), isFalse);
  });

  testWidgets('the wave is behind the text and takes no touch', (tester) async {
    await open(tester, _league());
    final wave = tester.getRect(find.byType(WaveReveal));
    final headline = tester.getRect(find.text('You won.'));
    expect(wave.top, lessThan(headline.top));
    expect(wave.width, 390);
    // Painted first: the text is above it.
    final order = [
      for (final element
          in find
              .byWidgetPredicate((w) => w is WaveReveal || w is RepaintBoundary)
              .evaluate())
        element.widget.runtimeType,
    ];
    expect(
      order.indexOf(WaveReveal),
      lessThan(order.lastIndexOf(RepaintBoundary)),
    );
    // A button works while the wave runs.
    expect(running(), isTrue);
    await tester.tap(find.text('Choose next week’s cities'));
    expect(game.tab, GameTab.cities);
    await tester.pumpAndSettle();
  });

  for (final (name, mine, theirs, text) in [
    ('a loss', 40.0, 42.9, 'You lost.'),
    ('a tie', 42.9, 42.9, 'Tied.'),
  ]) {
    testWidgets('$name gets no wave, and it is seen', (tester) async {
      final repository = _league(mine: mine, theirs: theirs);
      await open(tester, repository);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(WaveReveal), findsNothing);
      expect(running(), isFalse);
      expect(await repository.seeResult(3), isFalse);
    });
  }

  testWidgets('Reduce Motion: no wave, and the result is seen', (tester) async {
    final repository = _league();
    await open(tester, repository, reduceMotion: true);
    expect(find.text('You won.'), findsOneWidget);
    expect(find.byType(DistortionWave), findsNothing);
    expect(running(), isFalse);
    // Motion comes back: the result is not new any more.
    await open(tester, repository);
    expect(running(), isFalse);
  });

  testWidgets('a wave that is late does not play', (tester) async {
    Widget at(bool play) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Center(
          child: SizedBox(
            width: 390,
            height: Sizes.waveHeight,
            child: WaveReveal(play: play),
          ),
        ),
      ),
    );
    await tester.pumpWidget(at(false));
    await tester.pump();
    await tester.pump(Motion.waveWait + const Duration(milliseconds: 1));
    await tester.pumpWidget(at(true));
    await tester.pump();
    expect(running(), isFalse);
  });

  test('a seen result stays seen when the app starts again', () {
    final folder = Directory.systemTemp.createTempSync('seen');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/support/seen-results.json');
    expect(SeenResults(file).see('fisher-hall/3'), isTrue);
    expect(SeenResults(file).see('fisher-hall/3'), isFalse);
    expect(SeenResults(file).see('fisher-hall/4'), isTrue);
    expect(jsonDecode(file.readAsStringSync()), {
      'seenResults': ['fisher-hall/3', 'fisher-hall/4'],
    });
    // A file that is not JSON counts as nothing seen.
    file.writeAsStringSync('?');
    expect(SeenResults(file).see('fisher-hall/3'), isTrue);
  });
}
