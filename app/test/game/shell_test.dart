import 'dart:io';
import 'dart:ui' as ui;

import 'package:fantasy_weather/game/city_sheet.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/home.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  late FakeGlobe globe;
  late GameController game;
  var globeTaps = 0;
  var globePans = 0;

  Future<void> start(
    WidgetTester tester, {
    Widget? background,
    bool reduceMotion = false,
  }) async {
    usePhone(tester);
    globe = FakeGlobe();
    game = GameController(repository: sampleRepository(), globe: globe);
    globeTaps = 0;
    globePans = 0;
    addTearDown(game.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(disableAnimations: reduceMotion),
          child: ListenableBuilder(
            listenable: game,
            builder: (context, _) => RepaintBoundary(
              key: const ValueKey('screen'),
              child: GameShell(
                game: game,
                background:
                    background ??
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => globeTaps++,
                      onPanUpdate: (_) => globePans++,
                      child: const ColoredBox(color: Color(0xff000000)),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // A closed card stays laid out offstage, below the screen.
  double sheetTop(WidgetTester tester) => tester
      .getTopLeft(find.byKey(const ValueKey('city-sheet'), skipOffstage: false))
      .dy;

  testWidgets('Home sits where the board puts it', (tester) async {
    await start(tester);
    expect(tester.getTopLeft(find.byType(LeagueHeader)), const Offset(20, 58));
    expect(
      tester.getRect(find.byType(MatchupCard)),
      const Rect.fromLTWH(16, 112, 358, 118),
    );
    expect(tester.getRect(find.byType(MetricSwitch)).top, 696);
    expect(tester.getRect(find.byType(MetricSwitch)).height, 48);
    expect(tester.getTopLeft(find.text('Home')).dy, greaterThan(760));
    expect(find.text('Week 4 · Live'.toUpperCase()), findsOneWidget);
    // Home adds no shift to the globe's own home pose.
    expect(globe.calls, contains('shift 0.00'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('only real controls take touches', (tester) async {
    await start(tester);
    // Open space, the league name and the legend all belong to the globe.
    await tester.tapAt(const Offset(195, 450));
    await tester.tapAt(const Offset(195, 300));
    await tester.tapAt(tester.getCenter(find.text('Fisher Hall')));
    await tester.tapAt(tester.getCenter(find.text('Normal')));
    await tester.tapAt(const Offset(195, 680));
    expect(globeTaps, 5);
    // A control keeps its touch.
    await tester.tap(find.text('Snow'));
    expect(globeTaps, 5);
    expect(globe.metric, Metric.snow);
  });

  testWidgets('a tapped city flies, hides the tabs and raises the card', (
    tester,
  ) async {
    await start(tester);
    // Laid out before the first tap, and not on stage.
    expect(find.byKey(const ValueKey('city-sheet')), findsNothing);
    expect(
      find.byKey(const ValueKey('city-sheet'), skipOffstage: false),
      findsOneWidget,
    );

    globe.tap('Buffalo');
    await tester.pump();
    // The bars change to the city's own slot and the camera leaves at once.
    expect(globe.calls, containsAllInOrder(['metric snow', 'focus Buffalo']));
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(844 - 336, 0.01));
    expect(find.text('Buffalo'), findsOneWidget);
    expect(find.text('WEEK 4 · DAY 6 OF 7'), findsOneWidget);
    // The tab bar is below the screen and Home's controls take no touch.
    expect(tester.getTopLeft(find.text('Home')).dy, greaterThan(844));
    // The space above the card still belongs to the globe.
    await tester.tapAt(const Offset(195, 300));
    expect(globeTaps, 1);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(globe.calls.last, startsWith('shift'));
    expect(globe.calls, contains('release'));
    expect(game.city, isNull);
    // Home gets back the metric the player chose there.
    expect(globe.metric, Metric.rain);
    expect(sheetTop(tester), closeTo(844, 0.01));
    expect(tester.getTopLeft(find.text('Home')).dy, lessThan(844));
  });

  testWidgets('the card drags with the finger and a pull down dismisses it', (
    tester,
  ) async {
    await start(tester);
    globe.tap('New Orleans');
    await tester.pumpAndSettle();

    final finger = await tester.startGesture(const Offset(195, 530));
    await finger.moveBy(const Offset(0, 30)); // past the touch slop
    await tester.pump();
    final held = sheetTop(tester);
    await finger.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(sheetTop(tester) - held, closeTo(60, 0.01));
    // Up past the rest point: it follows, but less.
    await finger.moveBy(const Offset(0, -240));
    await tester.pump();
    expect(sheetTop(tester), lessThan(508));
    expect(sheetTop(tester), greaterThan(508 - 150 * 0.55));
    await finger.up();
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(508, 0.01));
    expect(game.city, 'New Orleans');

    await tester.flingFrom(const Offset(195, 540), const Offset(0, 160), 1200);
    // The camera returns as soon as the finger lets go.
    expect(game.city, isNull);
    expect(globe.calls, contains('release'));
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets('a tap on empty globe closes the card', (tester) async {
    await start(tester);
    globe.tap('Seattle');
    await tester.pumpAndSettle();
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(game.city, isNull);
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets('Bench and Start change the matchup', (tester) async {
    await start(tester);
    globe.tap('Buffalo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench'));
    await tester.pumpAndSettle();
    expect(find.text('Bench · Lake Effect Mob'), findsOneWidget);
    expect(game.league!.home.score, closeTo(70.4, 0.001));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Starting · Lake Effect Mob'), findsOneWidget);
    expect(game.league!.home.score, closeTo(106.9, 0.001));

    // The bench city has no open slot.
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    globe.tap('Miami');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Lineup full. Bench a starter first.'), findsOneWidget);
  });

  testWidgets('Reduce Motion places the card without a slide', (tester) async {
    await start(tester, reduceMotion: true);
    globe.tap('Chicago');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(sheetTop(tester), closeTo(508, 0.01));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets('the other tabs say Coming soon', (tester) async {
    await start(tester);
    for (final tab in ['Matchup', 'Team', 'Cities', 'League']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.text('Coming soon'), findsOneWidget);
      expect(game.tab.label, tab);
      // The page covers the globe.
      await tester.tapAt(const Offset(195, 300));
      expect(globeTaps, 0);
    }
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 450));
    expect(globeTaps, 1);
  });

  testWidgets('labels show for the top movers and the selection only', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(CityLabel), findsNothing);
    globe.anchors = {
      for (final (i, city) in game.league!.home.cities.indexed)
        city.name: Offset(40.0 + 45 * i, 290.0 + 48 * i),
    };
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(find.byType(CityLabel), findsNWidgets(2));
    expect(find.text('New Orleans'), findsOneWidget);
    expect(find.text('27.0'), findsOneWidget);
    expect(find.text('San Antonio'), findsOneWidget);
    expect(find.text('Seattle'), findsNothing);

    // A label is a control: it opens its city.
    await tester.tap(find.text('San Antonio'));
    await tester.pumpAndSettle();
    expect(game.city, 'San Antonio');
    expect(find.byType(CitySheet), findsOneWidget);
    // The open city's amount sits at its bar.
    expect(find.text('0.16 in'), findsNWidgets(2));
  });

  testWidgets('with labels on screen the globe still gets taps and pans', (
    tester,
  ) async {
    await start(tester);
    globe.anchors = {
      for (final (i, city) in game.league!.home.cities.indexed)
        city.name: Offset(40.0 + 45 * i, 290.0 + 48 * i),
    };
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(find.byType(CityLabel), findsNWidgets(2));

    // Everywhere on the map that is not a pill: over bars, beside a pill,
    // on a pointer line, in open space.
    final pills = [
      for (final label in find.byType(CityLabel).evaluate())
        tester.getRect(find.byWidget(label.widget)),
    ];
    var expected = 0;
    for (var y = 250.0; y <= 680; y += 43) {
      for (var x = 12.0; x <= 380; x += 46) {
        final at = Offset(x, y);
        if (pills.any((pill) => pill.inflate(2).contains(at))) continue;
        await tester.tapAt(at);
        expected++;
      }
    }
    expect(expected, greaterThan(70));
    expect(globeTaps, expected);

    await tester.dragFrom(const Offset(60, 600), const Offset(100, 0));
    await tester.dragFrom(const Offset(300, 320), const Offset(-80, 60));
    expect(globePans, greaterThan(0));
    expect(game.city, isNull);

    // The same holds above an open card, with its callout on screen.
    await tester.tap(find.text('New Orleans'));
    await tester.pumpAndSettle();
    final before = globeTaps;
    for (final at in const [
      Offset(40, 200),
      Offset(200, 300),
      Offset(350, 450),
    ]) {
      await tester.tapAt(at);
    }
    expect(globeTaps, before + 3);
    final pans = globePans;
    await tester.dragFrom(const Offset(200, 250), const Offset(90, 40));
    expect(globePans, greaterThan(pans));
  });

  testWidgets('a label never covers another roof or another label', (
    tester,
  ) async {
    await start(tester);
    Rect pill(String name) {
      final target = tester.getRect(
        find.ancestor(of: find.text(name), matching: find.byType(CityLabel)),
      );
      return Rect.fromLTRB(
        target.left,
        target.top + 9,
        target.right,
        target.bottom - 9,
      );
    }

    // New Orleans has a roof right above it and one to its right.
    globe.anchors = {
      'New Orleans': const Offset(200, 400),
      'San Antonio': const Offset(120, 470),
      'Chicago': const Offset(200, 372),
      'Buffalo': const Offset(262, 392),
    };
    globe.tap(null);
    await tester.pumpAndSettle();
    final label = pill('New Orleans');
    for (final roof in [const Offset(200, 372), const Offset(262, 392)]) {
      expect(label.inflate(8).contains(roof), isFalse, reason: '$label $roof');
    }
    expect(label.overlaps(pill('San Antonio')), isFalse);
    expect(label.left, greaterThanOrEqualTo(8));

    // Roofs on every side: the label gives way and takes no touch.
    globe.anchors = {
      'San Antonio': const Offset(120, 600),
      'New Orleans': const Offset(200, 400),
      for (final (i, name) in [
        'Chicago',
        'Buffalo',
        'Denver',
        'Seattle',
        'Phoenix',
        'Miami',
      ].indexed)
        name: Offset(110.0 + 36 * i, 380.0 + 14 * (i % 4)),
    };
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(pill('New Orleans').bottom, lessThan(0));
    expect(pill('San Antonio').top, greaterThan(230));
    await tester.tapAt(const Offset(200, 380));
    expect(game.city, isNull);
  });

  // The boards' own captures behind the real widgets, for the side by side
  // images in docs/screens. Run tool/compare-boards.sh.
  final renders = Platform.environment['SCREENS_RENDER'];
  for (final (name, capture, top, city) in [
    ('home', 'bars-overview.jpg', 110.0, null),
    ('city', 'bars-skyline.jpg', 0.0, 'New Orleans'),
  ]) {
    testWidgets('golden: $name', (tester) async {
      Widget? background;
      if (renders != null) {
        final image = FileImage(File('docs/captures/$capture'));
        await tester.runAsync(() async {
          final stream = image.resolve(ImageConfiguration.empty);
          final done = Future<void>(() async {
            var loaded = false;
            stream.addListener(ImageStreamListener((_, _) => loaded = true));
            while (!loaded) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
          });
          await done;
        });
        background = Stack(
          children: [
            Positioned(
              top: top,
              left: 0,
              width: 390,
              height: 848,
              child: Image(image: image, fit: BoxFit.cover),
            ),
          ],
        );
      }
      await start(tester, background: background);
      if (city != null) {
        globe.tap(city);
        await tester.pumpAndSettle();
      }
      if (renders == null) {
        await expectLater(
          find.byType(GameShell),
          matchesGoldenFile('goldens/$name.png'),
        );
        return;
      }
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('screen')),
      );
      await tester.runAsync(() async {
        final picture = await boundary.toImage(pixelRatio: 2);
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        File('$renders/$name.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
