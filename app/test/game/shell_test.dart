import 'dart:io';
import 'dart:ui' as ui;

import 'package:fantasy_weather/game/city_sheet.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/game_controller.dart';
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

  // The 390 x 844 phone: the header starts at 62, the tab bar is 84 high and
  // the city card is 444 high.
  const cardTop = 844 - CitySheet.contentHeight - 34;
  const rowsTop = 844 - 84 - WeekRows.tall;

  Future<void> start(
    WidgetTester tester, {
    Widget? background,
    bool reduceMotion = false,
    String state = 'sunday',
    Size? size,
  }) async {
    usePhone(tester);
    if (size != null) tester.view.physicalSize = size * 2;
    globe = FakeGlobe();
    game = GameController(
      repository: sampleRepository(state: state),
      globe: globe,
    );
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

  double rowsAt(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('week-rows'))).dy;

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label).last);
    await tester.pumpAndSettle();
  }

  /// Places four of my cities' roofs in the clear band of This week.
  void anchor() {
    globe.anchors = const {
      'Buffalo': Offset(90, 360),
      'Bangor': Offset(290, 364),
      'Seattle': Offset(190, 300),
      'Chicago': Offset(345, 298),
    };
    globe.tap(null);
  }

  testWidgets('This week sits where the board puts it', (tester) async {
    await start(tester);
    // The header is 144 points with the status bar: 62, then the score bar.
    expect(
      tester.getRect(find.byType(ScoreBar)),
      const Rect.fromLTWH(16, 62, 358, 82),
    );
    // The league's mark and name are on League, not here.
    expect(find.text('Fisher Hall').hitTestable(), findsNothing);
    expect(find.text('Week 4'), findsOneWidget);
    expect(find.text('+2.3'), findsOneWidget);
    // Three tabs, with their names.
    for (final label in ['This week', 'My cities', 'League']) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    expect(tester.getTopLeft(find.text('League')).dy, greaterThan(760));
    // The rows open on the tall height: five of the seven in view.
    expect(rowsAt(tester), closeTo(rowsTop, 0.5));
    expect(find.byType(WeekRow), findsAtLeastNWidgets(5));
    expect(find.text('Buffalo'), findsOneWidget);
    // No line of words on the globe.
    expect(find.textContaining('can still change it'), findsNothing);
    expect(find.textContaining('pts'), findsNothing);
    // No weather switch and no legend on the first screen.
    expect(find.byType(MetricSwitch).hitTestable(), findsNothing);
    // The bars show the weather of my best city, and the planet is lifted
    // clear of the rows.
    expect(globe.metric, Metric.snow);
    expect(globe.calls.last, startsWith('shift -0.'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('only real controls take touches', (tester) async {
    await start(tester);
    // Open space, the other team's name and the shadow above the
    // rows all belong to the globe.
    await tester.tapAt(const Offset(195, 330));
    await tester.tapAt(const Offset(300, 270));
    await tester.tapAt(tester.getCenter(find.text('Dew Point Dynasty').first));
    await tester.tapAt(tester.getCenter(find.text('You').first));
    await tester.tapAt(const Offset(195, rowsTop - 6));
    expect(globeTaps, 5);
    // The rows keep their touches.
    await tester.tapAt(const Offset(195, rowsTop + 10));
    expect(globeTaps, 5);
  });

  testWidgets('a tap on the scores opens the guess, any tap closes it', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(GuessCard), findsNothing);
    await tester.tap(find.text('106.9'));
    await tester.pumpAndSettle();
    expect(find.text('43% chance you win.'), findsOneWidget);
    await tester.tapAt(const Offset(195, 600));
    await tester.pumpAndSettle();
    expect(find.byType(GuessCard), findsNothing);
    // That tap closed the guess and did nothing else.
    expect(game.city, isNull);
    expect(globeTaps, 0);
  });

  testWidgets('the guess points at the score that was tapped', (tester) async {
    await start(tester);
    double caret() => tester
        .getCenter(
          find.descendant(
            of: find.byType(GuessCard),
            matching: find.byType(CustomPaint),
          ),
        )
        .dx;
    final mine = tester.getCenter(find.text('106.9')).dx;
    final theirs = tester.getCenter(find.text('104.6')).dx;
    await tester.tap(find.text('104.6'), warnIfMissed: false);
    // It grows: half way it shows, and is not at its full size.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final growing = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(GuessCard),
        matching: find.byType(Opacity),
      ),
    );
    expect(growing.opacity, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(caret(), closeTo(theirs, 0.5));
    // The other score: the guess stays open and its caret slides there.
    await tester.tap(find.text('106.9'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byType(GuessCard), findsOneWidget);
    expect(caret(), inExclusiveRange(mine, theirs));
    await tester.pumpAndSettle();
    expect(caret(), closeTo(mine, 0.5));
    // The same score again closes it.
    await tester.tap(find.text('106.9'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(GuessCard), findsNothing);
  });

  testWidgets('each touch has one haptic, from one owner', (tester) async {
    await start(tester);
    final felt = hearHaptics(tester);
    // A tab, a score, a chip, a line of the menu: the tick of a choice.
    await tab(tester, 'League');
    await tab(tester, 'This week');
    await tester.tap(find.text('106.9'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Week 4, choose a week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week 4').last);
    await tester.pumpAndSettle();
    expect(felt, List.filled(5, 'selectionClick'));
    felt.clear();

    // A row that opens a pair: the globe gives that haptic, not Flutter.
    // The touch is on the sheet too, and a sheet that did not move is
    // silent.
    await tester.tap(find.text('New Orleans'));
    await tester.pumpAndSettle();
    expect(game.duel, 1);
    expect(felt, isEmpty);
    // Back to the list by the scores: a tick.
    await tester.tap(find.bySemanticsLabel(RegExp('all cities')));
    await tester.pumpAndSettle();
    expect(felt, ['selectionClick']);
    felt.clear();

    // A sheet that a finger let go: one light impact when it is at rest.
    await tester.dragFrom(
      const Offset(195, rowsTop + 10),
      const Offset(0, 140),
    );
    await tester.pump();
    expect(felt, isEmpty);
    await tester.pumpAndSettle();
    expect(felt, ['lightImpact']);
    felt.clear();

    // My cities: the first tap picks (a tick), the second changes the
    // lineup ("Saved": success).
    await tab(tester, 'My cities');
    felt.clear();
    final next = game.league!.lineup;
    final counts = next.firstWhere((row) => row.$2.starts).$1;
    final sits = next.firstWhere((row) => !row.$2.starts).$1;
    await game.pick(counts);
    await game.pick(sits);
    expect(felt.first, 'selectionClick');
    expect(felt.last, anyOf('successNotification', 'warningNotification'));
    expect(felt, hasLength(2));
  });

  testWidgets('another city in an open card cross-fades in place', (
    tester,
  ) async {
    await start(tester);
    game.openCity('Buffalo');
    await tester.pumpAndSettle();
    final top = sheetTop(tester);
    game.openCity('Seattle');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // Both contents show for a moment, and the sheet stays where it is.
    expect(find.byType(CitySheet), findsNWidgets(2));
    expect(sheetTop(tester), top);
    await tester.pumpAndSettle();
    expect(find.byType(CitySheet), findsOneWidget);
    expect(
      tester.widget<CitySheet>(find.byType(CitySheet)).city.name,
      'Seattle',
    );
  });

  testWidgets('the rows sheet rests at its detents and moves as one piece', (
    tester,
  ) async {
    await start(tester);
    await tester.dragFrom(
      const Offset(195, rowsTop + 10),
      const Offset(0, 140),
    );
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(844 - 84 - WeekRows.short, 0.5));
    // The globe above the lower rows takes touches down to their edge.
    await tester.tapAt(const Offset(195, 844 - 84 - WeekRows.short - 6));
    expect(globeTaps, 1);
    final lifted = globe.calls.last;
    // A drag on a row, not on the handle, moves the whole sheet too.
    await tester.dragFrom(const Offset(195, 700), const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(rowsTop, 0.5));
    // The planet moved with each rest height.
    expect(globe.calls.last, isNot(lifted));

    // At five rows the last places are under the tab bar. A drag up does
    // not scroll: it lifts the sheet to the height that shows all seven.
    expect(find.text('Denver').hitTestable(), findsNothing);
    await tester.dragFrom(const Offset(195, 640), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(844 - 84 - WeekRows.full(7), 0.5));
    expect(find.text('Denver').hitTestable(), findsOneWidget);
    expect(find.byType(WeekRow).hitTestable(), findsNWidgets(7));

    // Past the highest detent the sheet itself stretches a little: the
    // handle stays on its top edge and the first row under the handle.
    final sheet = find.byKey(const ValueKey('week-rows'));
    final finger = await tester.startGesture(const Offset(195, 400));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -120));
    await tester.pump();
    final top = rowsAt(tester);
    expect(
      top,
      inExclusiveRange(
        844 - 84 - WeekRows.full(7) - 120,
        844 - 84 - WeekRows.full(7),
      ),
    );
    expect(
      tester
          .getTopLeft(
            find.descendant(of: sheet, matching: find.byType(Grabber)),
          )
          .dy,
      top,
    );
    expect(
      tester.getTopLeft(find.byType(WeekRow).first).dy,
      top + Grabber.height,
    );
    await finger.up();
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(844 - 84 - WeekRows.full(7), 0.5));

    // A flick down goes past the detents between to the lowest: the
    // handle alone.
    await tester.flingFrom(const Offset(195, 400), const Offset(0, 120), 2400);
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(844 - 84 - WeekRows.handle, 0.5));
  });

  testWidgets('on a short phone the list scrolls only at the highest detent', (
    tester,
  ) async {
    await start(tester, size: const Size(390, 700));
    // 700 high: the header takes 144, the labels 44 and the tab bar 84.
    // That leaves 428 for a sheet whose seven rows need 440.
    const full = 428.0, foot = 700.0 - 84;
    final first = find.byType(WeekRow).first;
    await tester.dragFrom(const Offset(195, foot - 100), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(foot - full, 0.5));
    expect(tester.getTopLeft(first).dy, closeTo(foot - full + 20, 0.5));

    // One drag: up scrolls the list to its end (12 points) and then
    // stretches the sheet. The handle never leaves the sheet's top.
    final finger = await tester.startGesture(const Offset(195, foot - 200));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -8));
    await tester.pump();
    expect(rowsAt(tester), closeTo(foot - full, 0.5));
    expect(tester.getTopLeft(first).dy, lessThan(foot - full + 20));
    // Down in the same drag: the list goes back to its start first, and
    // then the sheet comes down with the finger.
    await finger.moveBy(const Offset(0, 100));
    await tester.pump();
    final top = rowsAt(tester);
    expect(top, greaterThan(foot - full + 50));
    expect(tester.getTopLeft(first).dy, closeTo(top + 20, 0.5));
    await finger.up();
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(foot - WeekRows.tall, 0.5));
  });

  testWidgets('a tapped row shows its two cities alone, with a caption', (
    tester,
  ) async {
    await start(tester);
    final list = rowsAt(tester);
    await tester.tap(find.text('New Orleans'));
    await tester.pump();
    // One command with the two cities and the part of the screen they get:
    // from the header (144) to the caption (84 of tab bar and 80 of sheet).
    expect(globe.calls.last, 'pair New Orleans Portland top 144 bottom 164');
    expect(game.duel, 1);
    // Half way the row is between its place in the list and the caption.
    await tester.pump(const Duration(milliseconds: 150));
    final caption = find.byKey(const ValueKey('duel-caption'));
    final moving = tester.getTopLeft(
      find.descendant(of: caption, matching: find.byType(WeekRow)),
    );
    expect(moving.dy, inExclusiveRange(list + 80, 844 - 84 - 60));
    await tester.pumpAndSettle();
    // The caption is one row in a one-row sheet above the tab bar.
    expect(
      tester.getRect(caption),
      const Rect.fromLTWH(0, 844 - 84 - 80, 390, 80),
    );
    final row = find.descendant(of: caption, matching: find.byType(WeekRow));
    expect(tester.getTopLeft(row).dy, 844 - 84 - 60);
    expect(
      find.descendant(of: row, matching: find.text('New Orleans')),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.text('Portland')), findsOne);
    // The other rows and the labels are out of the way, and the globe has
    // the touches above the caption.
    expect(find.text('Buffalo').hitTestable(), findsNothing);
    await tester.tapAt(const Offset(195, 500));
    expect(globeTaps, 1);
    // The tab bar stays.
    expect(tester.getTopLeft(find.text('League')).dy, lessThan(844));

    // A swipe to the side shows the next pair, and one before it.
    await tester.fling(caption, const Offset(-120, 0), 800);
    await tester.pumpAndSettle();
    expect(game.duel, 2);
    expect(globe.calls.last, 'pair Chicago Kansas City top 144 bottom 164');
    await tester.fling(caption, const Offset(120, 0), 800);
    await tester.fling(caption, const Offset(120, 0), 800);
    await tester.pumpAndSettle();
    expect(game.duel, 0);
    expect(globe.calls.last, 'pair Buffalo Cleveland top 144 bottom 164');

    // A name in the caption opens its city card, and the pair is back
    // under it when the card closes.
    await tester.tap(find.descendant(of: row, matching: find.text('Buffalo')));
    await tester.pumpAndSettle();
    expect(game.city, 'Buffalo');
    expect(sheetTop(tester), closeTo(cardTop, 0.01));
    expect(find.text('7.3 in of snow, so 36.5 points.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(game.city, isNull);
    expect(game.duel, 0);
    expect(globe.calls.last, 'pair Buffalo Cleveland top 144 bottom 164');

    // A tap on the scores of the caption goes back to the list.
    await tester.tap(find.descendant(of: row, matching: find.text('36.5')));
    await tester.pumpAndSettle();
    expect(game.duel, isNull);
    // Once for the city card, which took the place of the pair, and once now.
    expect(globe.calls.where((c) => c == 'clear pair'), hasLength(2));
    expect(caption, findsNothing);
    expect(rowsAt(tester), closeTo(list, 0.5));
    expect(find.text('Buffalo').hitTestable(), findsOneWidget);

    // A pull up on the caption does the same.
    await tester.tap(find.text('Seattle'));
    await tester.pumpAndSettle();
    expect(game.duel, 3);
    await tester.fling(caption, const Offset(0, -90), 700);
    await tester.pumpAndSettle();
    expect(game.duel, isNull);
  });

  testWidgets('a pinch out on the globe goes back to the list', (tester) async {
    await start(tester);
    await tester.tap(find.text('Chicago'));
    await tester.pumpAndSettle();
    expect(game.duel, 2);
    globe.pinchOut();
    await tester.pumpAndSettle();
    expect(game.duel, isNull);
    // The globe cleared the pair itself: no command goes back.
    expect(globe.calls, isNot(contains('clear pair')));
    expect(find.text('Buffalo').hitTestable(), findsOneWidget);
  });

  testWidgets('one warm-up draw at rest, and none during a change', (
    tester,
  ) async {
    await start(tester);
    // A page is open when the time comes: the draw waits.
    game.show(GameTab.league);
    await tester.pump();
    expect(find.byType(WarmUp), findsNothing);
    await tester.pump(Motion.warmAfter * 1.2);
    await tester.pump();
    expect(find.byType(WarmUp), findsNothing);
    game.show(GameTab.week);
    // In small steps: the draw stays for a few frames only.
    for (var i = 0; i < 80 && find.byType(WarmUp).evaluate().isEmpty; i++) {
      await tester.pump(Motion.warmFor * 0.4);
    }
    // Almost clear, and it takes no touch.
    expect(find.byType(WarmUp), findsOneWidget);
    expect(
      tester
          .widget<Opacity>(
            find
                .descendant(
                  of: find.byType(WarmUp),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity,
      lessThan(0.005),
    );
    await tester.tap(find.text('Buffalo'));
    await tester.pump(Motion.warmFor);
    await tester.pump();
    expect(find.byType(WarmUp), findsNothing);
    expect(game.city ?? game.duel, isNotNull);
    // Once only.
    await tester.pump(Motion.warmAfter * 2);
    await tester.pump();
    expect(find.byType(WarmUp), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('Share sends the result card and one line', (tester) async {
    await start(tester);
    game.show(GameTab.league);
    game.open(GamePage.result);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Share'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    expect(globe.shared, hasLength(1));
    expect(
      globe.shared.single.$1,
      'I won 51.0 to 42.9 against Jet Streamers in Fantasy Snowfall.',
    );
    // A picture went with it.
    expect(globe.shared.single.$2, greaterThan(1000));
  });

  testWidgets('no duel where a side has no score', (tester) async {
    await start(tester, state: 'monday');
    // Before the first report a row opens the city, as before.
    await tester.tap(find.text('New Orleans'));
    await tester.pumpAndSettle();
    expect(game.duel, isNull);
    expect(game.city, 'New Orleans');
    expect(globe.calls.where((c) => c.startsWith('pair')), isEmpty);
  });

  testWidgets('Reduce Motion: the caption does not travel', (tester) async {
    await start(tester, reduceMotion: true);
    await tester.tap(find.text('Chicago'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final row = find.descendant(
      of: find.byKey(const ValueKey('duel-caption')),
      matching: find.byType(WeekRow),
    );
    // It is at its place at once and only fades in.
    expect(tester.getTopLeft(row).dy, 844 - 84 - 60);
    await tester.pumpAndSettle();
    expect(game.duel, 2);
  });

  testWidgets('a city card opens, hides the tabs and closes', (tester) async {
    await start(tester);
    // Laid out before the first tap, and not on stage.
    expect(find.byKey(const ValueKey('city-sheet')), findsNothing);
    expect(
      find.byKey(const ValueKey('city-sheet'), skipOffstage: false),
      findsOneWidget,
    );

    game.openCity('Buffalo');
    await tester.pump();
    // The bars change to the city's own place and the camera leaves at once.
    expect(globe.calls, containsAllInOrder(['metric snow', 'focus Buffalo']));
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(cardTop, 0.01));
    expect(find.byType(CitySheet), findsOneWidget);
    expect(find.text('7.3 in of snow, so 36.5 points.'), findsOneWidget);
    // The tab bar is below the screen.
    expect(tester.getTopLeft(find.text('League')).dy, greaterThan(844));
    // The space above the card still belongs to the globe.
    await tester.tapAt(const Offset(195, 300));
    expect(globeTaps, 1);

    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(globe.calls.last, startsWith('shift'));
    expect(globe.calls, contains('release'));
    expect(game.city, isNull);
    // This week gets back its own bars.
    expect(globe.metric, Metric.snow);
    expect(sheetTop(tester), closeTo(844, 0.01));
    expect(tester.getTopLeft(find.text('League')).dy, lessThan(844));
  });

  testWidgets('a tapped bar on the globe opens the card too', (tester) async {
    await start(tester);
    globe.tap('Sioux Falls');
    await tester.pumpAndSettle();
    expect(game.city, 'Sioux Falls');
    expect(find.text('Dew Point Dynasty’s city'), findsOneWidget);
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(game.city, isNull);
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets(
    'the globe hears when the card starts to move and when it rests',
    (tester) async {
      await start(tester);
      expect(globe.sheetEdges, isEmpty);
      // The spring that opens the card: one edge up, one edge down.
      globe.tap('New Orleans');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(globe.sheetEdges, [true]);
      await tester.pumpAndSettle();
      expect(globe.sheetEdges, [true, false]);

      // A drag: active from the touch, through the release spring, to rest.
      final finger = await tester.startGesture(const Offset(195, cardTop + 22));
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(globe.sheetEdges, [true, false, true]);
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(globe.sheetEdges, [true, false, true]);
      // A finger that takes the sheet from its spring keeps it active.
      final again = await tester.startGesture(const Offset(195, cardTop + 40));
      await tester.pump(const Duration(milliseconds: 30));
      expect(globe.sheetEdges, [true, false, true]);
      // A drag that the system takes away ends as a release does.
      await again.cancel();
      await tester.pumpAndSettle();
      expect(globe.sheetEdges, [true, false, true, false]);

      // Closing is one more pair, and nothing after it.
      await tester.tap(find.bySemanticsLabel('Back').hitTestable());
      await tester.pumpAndSettle();
      expect(globe.sheetEdges, [true, false, true, false, true, false]);
    },
  );

  testWidgets('the globe hears when the rows or a duel move', (tester) async {
    await start(tester);
    expect(globe.sheetEdges, isEmpty);
    // A drag of the rows: active while the finger holds it, at rest after
    // the sheet reaches a rest height.
    final rows = find.byKey(const ValueKey('week-rows'));
    final finger = await tester.startGesture(
      tester.getTopLeft(rows) + const Offset(195, 10),
    );
    await finger.moveBy(const Offset(0, 30));
    await finger.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(globe.sheetEdges, [true]);
    // A finger that holds the sheet still keeps it active.
    await tester.pump(const Duration(milliseconds: 400));
    expect(globe.sheetEdges, [true]);
    await finger.up();
    await tester.pumpAndSettle();
    expect(globe.sheetEdges, [true, false]);

    // The move to a caption and back is one pair each.
    await tester.tap(find.text('Chicago'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(globe.sheetEdges, [true, false, true]);
    await tester.pumpAndSettle();
    expect(globe.sheetEdges, [true, false, true, false]);
  });

  testWidgets('the card drags with the finger and a pull down dismisses it', (
    tester,
  ) async {
    await start(tester);
    globe.tap('New Orleans');
    await tester.pumpAndSettle();

    final finger = await tester.startGesture(const Offset(195, cardTop + 22));
    await finger.moveBy(const Offset(0, 30)); // past the touch slop
    await tester.pump();
    final held = sheetTop(tester);
    await finger.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(sheetTop(tester) - held, closeTo(60, 0.01));
    // Up past the rest point: it follows, but less.
    await finger.moveBy(const Offset(0, -240));
    await tester.pump();
    expect(sheetTop(tester), lessThan(cardTop));
    expect(sheetTop(tester), greaterThan(cardTop - 150 * 0.55));
    await finger.up();
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(cardTop, 0.01));
    expect(game.city, 'New Orleans');

    await tester.flingFrom(
      const Offset(195, cardTop + 32),
      const Offset(0, 160),
      1200,
    );
    // The camera returns as soon as the finger lets go.
    expect(game.city, isNull);
    expect(globe.calls, contains('release'));
    await tester.pumpAndSettle();
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets('Reduce Motion places the card without a slide', (tester) async {
    await start(tester, reduceMotion: true);
    globe.tap('Chicago');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(sheetTop(tester), closeTo(cardTop, 0.01));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(sheetTop(tester), closeTo(844, 0.01));
  });

  testWidgets('every bar has its own weather at the start', (tester) async {
    await start(tester);
    // No filter: the globe pins each bar to the weather of its own place.
    expect(game.filter, isNull);
    expect(globe.calls, isNot(contains(startsWith('filter'))));
    // The weather filter is not on the first screen.
    expect(find.byType(MetricSwitch), findsNothing);
    expect(find.bySemanticsLabel('Globe'), findsNothing);
  });

  testWidgets('the sheet goes down to its handle and shows the filter', (
    tester,
  ) async {
    await start(tester);
    const handle = 844 - 84 - WeekRows.handle;
    // A long swipe down: the sheet rests at its handle, above the tabs.
    await tester.fling(
      find.byKey(const ValueKey('rows-sheet')),
      const Offset(0, 320),
      1600,
    );
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(handle, 0.5));
    expect(find.bySemanticsLabel('This week').hitTestable(), findsWidgets);
    // The filter and its legend are over the globe now.
    expect(find.byType(MetricSwitch).hitTestable(), findsOneWidget);
    expect(find.text('Normal'), findsOneWidget);
    expect(
      tester.getRect(find.byType(MetricSwitch)).bottom,
      lessThan(handle - 8),
    );
    await tester.tap(find.text('Temp'));
    await tester.pumpAndSettle();
    expect(game.filter, Metric.temperature);
    expect(globe.calls, contains('filter temperature'));
    expect(globe.metric, Metric.temperature);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(game.filter, isNull);
    expect(
      globe.calls.where((call) => call.startsWith('filter')).last,
      'filter all',
    );
    // The rest of the globe still takes touches.
    await tester.tapAt(const Offset(195, 400));
    expect(globeTaps, 1);
    // A tap on the handle brings the rows back, and the filter goes.
    await tester.tap(find.bySemanticsLabel('Cities'));
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(rowsTop, 0.5));
    expect(find.byType(MetricSwitch), findsNothing);
    // The handle never left the top edge of the sheet.
    expect(
      tester.getRect(find.byType(Grabber).first).top,
      closeTo(rowsTop, 0.5),
    );
  });

  testWidgets('a drag up from the handle lifts the whole sheet', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.bySemanticsLabel('Cities'));
    await tester.pumpAndSettle();
    const handle = 844 - 84 - WeekRows.handle;
    expect(rowsAt(tester), closeTo(handle, 0.5));
    await tester.dragFrom(
      const Offset(195, handle + 10),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(rowsAt(tester), lessThan(handle - 100));
  });

  testWidgets('a week that ended has a crown on the winner’s score', (
    tester,
  ) async {
    await start(tester);
    bool crowned(bool end) => tester
        .widget<Crowned>(
          find.byWidgetPredicate((w) => w is Crowned && w.end == end),
        )
        .on;
    // The week in play has no winner.
    expect(crowned(true), isFalse);
    expect(crowned(false), isFalse);
    // Week 3: I won 51.0 to 42.9. The crown is on my score, on the edge
    // nearest the centre.
    await tester.runAsync(() => game.selectWeek(3));
    await tester.pumpAndSettle();
    expect(crowned(true), isTrue);
    expect(crowned(false), isFalse);
    final crown = tester.getCenter(
      find
          .byWidgetPredicate(
            (w) => w is GameIconView && w.icon == GameIcon.crown,
          )
          .first,
    );
    expect(crown.dx, closeTo(tester.getRect(find.text('51.0')).right, 16));
    // Week 2: they won.
    await tester.runAsync(() => game.selectWeek(2));
    await tester.pumpAndSettle();
    expect(crowned(true), isFalse);
    expect(crowned(false), isTrue);
    expect(find.text('Final'), findsNothing);
  });

  testWidgets('My cities and League lie over the live globe, at rest', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(BackdropFilter).evaluate().length, 2);
    expect(globe.sheetEdges, isEmpty);
    await tab(tester, 'My cities');
    // The globe is told to rest, once, and no touch gets through to it.
    expect(globe.sheetEdges, [true]);
    expect(find.byType(GlobeVeil), findsOneWidget);
    // No still picture of the globe. The cities' own toys are pictures of
    // the build.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is! AssetImage,
      ),
      findsNothing,
    );
    await tester.tapAt(const Offset(195, 700));
    await tester.tapAt(const Offset(20, 400));
    expect(globeTaps, 0);
    // This week is out from under the veil.
    expect(find.byType(ScoreBar).hitTestable(), findsNothing);
    await tab(tester, 'League');
    expect(globe.sheetEdges, [true]);
    await tab(tester, 'This week');
    expect(globe.sheetEdges, [true, false]);
    expect(find.byType(ScoreBar).hitTestable(), findsOneWidget);
  });

  testWidgets('a pair shows each city’s share on its score line', (
    tester,
  ) async {
    await start(tester);
    ShareBar bar() => tester.widget<ShareBar>(find.byType(ShareBar));
    expect(bar().mineCity, isNull);
    // The difference is under the lines, not beside my score.
    final lead = tester.getRect(find.text('+2.3'));
    final line = tester.getRect(find.byType(ShareBar));
    expect(lead.top, greaterThan(line.bottom));
    expect(lead.center.dx, inInclusiveRange(line.left, line.right));
    expect(line.left, lessThan(tester.getRect(find.text('106.9')).right + 16));
    // Buffalo against Cleveland: 36.5 of 106.9, and 0.5 of 104.6.
    await tester.tap(find.text('Buffalo'));
    await tester.pumpAndSettle();
    expect(game.duel, 0);
    expect(bar().mineCity, 36.5);
    expect(bar().theirsCity, 0.5);
    game.closeDuel();
    await tester.pumpAndSettle();
    expect(bar().mineCity, isNull);
  });

  testWidgets('the glow pulses, and is steady with Reduce Motion', (
    tester,
  ) async {
    Motion.loops = true;
    addTearDown(() => Motion.loops = false);
    Future<void> show(bool reduced) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: const Center(
              child: SizedBox(
                width: 200,
                child: ShareBar(mine: 100, theirs: 90, mineCity: 30),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }

    await show(false);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
    await show(true);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('How scoring works shows each rule with a sum to check', (
    tester,
  ) async {
    await start(tester);
    await tab(tester, 'League');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('How scoring works'));
    await tester.pumpAndSettle();
    expect(find.byType(RuleCard, skipOffstage: false), findsNWidgets(3));
    // Buffalo: 7.3 in of snow at 1 point for each 0.2 in is 36.5.
    final snow = tester.widget<WorkedExample>(
      find.byType(WorkedExample, skipOffstage: false).first,
    );
    expect(snow.city, 'Buffalo');
    expect(snow.steps, [
      ('Snow this week', '7.3 in'),
      ('1 point for each', '0.2 in'),
    ]);
    expect(snow.points, '36.5');
    // New Orleans: 2.67 in counts as 2.7, so the sum gives the 27.0.
    final rain = tester
        .widgetList<WorkedExample>(
          find.byType(WorkedExample, skipOffstage: false),
        )
        .firstWhere((example) => example.slot == Slot.rain);
    expect(rain.steps, contains(('Counted in whole tenths', '2.7 in')));
    expect(rain.points, '27.0');
    // Back goes to Settings.
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(game.page, GamePage.settings);
  });

  testWidgets('a first layout with no size does not choose the two rows', (
    tester,
  ) async {
    // The first frame of a launch can have no size. The sheet must still
    // start on five rows when the real size comes.
    usePhone(tester);
    tester.view.physicalSize = Size.zero;
    globe = FakeGlobe();
    game = GameController(repository: sampleRepository(), globe: globe);
    addTearDown(game.dispose);
    Widget app() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData.fromView(tester.view),
        child: ListenableBuilder(
          listenable: game,
          builder: (context, _) => GameShell(
            game: game,
            background: const ColoredBox(color: Color(0xff000000)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pump();
    tester.view.physicalSize = const Size(780, 1688);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(rowsAt(tester), closeTo(rowsTop, 0.5));
    expect(find.byType(WeekRow), findsAtLeastNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a list that scrolls stays under the top inset', (tester) async {
    // A small Android phone: 360 x 800, where My cities is longer than
    // the screen.
    await start(tester, size: const Size(360, 800));
    final inset = MediaQueryData.fromView(tester.view).padding.top;
    for (final label in ['My cities', 'League']) {
      await tab(tester, label);
      await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
      await tester.pumpAndSettle();
      // What scrolls up goes out of sight at the top of the list, and
      // the list starts under the status bar.
      final list = tester.getRect(find.byType(ListView).hitTestable().first);
      expect(list.top, greaterThanOrEqualTo(inset), reason: label);
    }
    await tab(tester, 'My cities');
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
    await tester.pumpAndSettle();
    // What can still be hit is inside the list, never above it.
    final list = tester.getRect(find.byType(ListView).hitTestable().first);
    for (final banner in find.text('Use it').hitTestable().evaluate()) {
      final box = banner.renderObject! as RenderBox;
      expect(
        box.localToGlobal(box.size.center(Offset.zero)).dy,
        greaterThan(list.top),
      );
    }
  });

  testWidgets('Android’s navigation bar covers no part of a tab', (
    tester,
  ) async {
    usePhone(tester);
    // Three-button navigation: 48 points at the foot of the screen.
    tester.view.padding = const FakeViewPadding(top: 94, bottom: 96);
    globe = FakeGlobe();
    game = GameController(repository: sampleRepository(), globe: globe);
    addTearDown(game.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view),
          child: ListenableBuilder(
            listenable: game,
            builder: (context, _) => GameShell(
              game: game,
              clearFoot: false,
              background: const ColoredBox(color: Color(0xff000000)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['This week', 'My cities', 'League']) {
      final target = tester.getRect(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 48 && w.width == 96,
          ),
        ),
      );
      expect(target.bottom, lessThanOrEqualTo(844 - 48), reason: label);
    }
  });

  testWidgets('the week chip opens a menu of the weeks that ended', (
    tester,
  ) async {
    await start(tester);
    // The globe got the week in play once, with no animation.
    expect(globe.calls, contains('league week 4 day 6 at once'));
    expect(find.byType(WeekMenu), findsNothing);
    expect(find.text('Now'), findsNothing);
    // The chip is a 44-point target.
    final chip = find.bySemanticsLabel('Week 4, choose a week');
    expect(tester.getSize(chip).height, 44);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    // Newest first. The week in play says "Now" and has the check. Weeks
    // to come are not listed, and no line says "Final".
    final menu = tester.widget<WeekMenu>(find.byType(WeekMenu));
    expect(
      [for (final e in menu.entries) '${e.title}: ${e.detail}'],
      [
        'Week 4: Now',
        'Week 3: Won 51.0–42.9',
        'Week 2: Lost 62.2–86.1',
        'Week 1: Won 74.1–47.6',
      ],
    );
    expect(
      [for (final e in menu.entries) e.checked],
      [true, false, false, false],
    );
    expect(find.textContaining('Final'), findsNothing);

    // A tap anywhere else closes it and does nothing else.
    await tester.tapAt(const Offset(60, 500));
    await tester.pumpAndSettle();
    expect(find.byType(WeekMenu), findsNothing);
    expect(game.city, isNull);
    expect(globeTaps, 0);
    expect(game.shown!.week, 4);
  });

  testWidgets('a week that ended is the same screen, frozen', (tester) async {
    await start(tester);
    await tester.tap(find.bySemanticsLabel('Week 4, choose a week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week 3'));
    await tester.pump();
    await tester.pump();
    // The bars move to that week and the camera stays: no pose, no focus.
    expect(globe.calls, contains('league week 3 day 7'));
    expect(globe.calls.where((c) => c.startsWith('focus')), isEmpty);
    // Half way, the scores are between the two weeks.
    await tester.pump(const Duration(milliseconds: 150));
    // Half way, my score rolls: it is in columns, a digit in each.
    expect(find.text('106.9'), findsNothing);
    expect(find.text('51.0'), findsNothing);
    expect(
      find.descendant(
        of: find
            .descendant(
              of: find.byType(ScoreBar),
              matching: find.byType(CountText),
            )
            .first,
        matching: find.byType(Text),
      ),
      findsAtLeastNWidgets(4),
    );
    await tester.pumpAndSettle();
    expect(find.text('+8.1'), findsOneWidget);
    expect(find.text('51.0'), findsOneWidget);
    expect(find.text('42.9'), findsOneWidget);
    expect(find.text('Jet Streamers'), findsOneWidget);
    // The chip names the week in teal: it is not the week in play. No
    // "Now" pill beside it, and no "Final".
    expect(find.text('Week 3'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Week 3')).style!.color,
      Ink.accentBright,
    );
    expect(find.text('Now'), findsNothing);
    expect(find.textContaining('Final'), findsNothing);
    // That week's rows: Seattle was my best city.
    expect(
      tester.widget<WeekRow>(find.byType(WeekRow).first).mine.name,
      'Seattle',
    );
    // The app guesses only about a week in play.
    await tester.tap(find.text('51.0'));
    await tester.pumpAndSettle();
    expect(find.byType(GuessCard), findsNothing);
    // My cities and League stay on the week in play.
    expect(game.league!.week, 4);
    await tab(tester, 'League');
    expect(find.text('Squall Line'), findsWidgets);
    expect(game.league!.games.first.first.name, 'Jet Streamers');
    await tab(tester, 'This week');
    expect(find.text('Week 3'), findsOneWidget);

    // A city of that week's opponent opens its card.
    game.openCity('Raleigh');
    await tester.pumpAndSettle();
    expect(game.city, 'Raleigh');
    expect(find.text('Jet Streamers’ city'), findsOneWidget);
    // Week 3 has its daily reports, so the card has its day bars.
    expect(find.byType(DayBars), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();

    // The first line of the menu goes back to the week in play.
    await tester.tap(find.bySemanticsLabel('Week 3, choose a week'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Week 4, Now'));
    await tester.pumpAndSettle();
    expect(game.shown!.week, 4);
    expect(tester.widget<Text>(find.text('Week 4')).style!.color, Ink.text);
    expect(find.text('+2.3'), findsOneWidget);
    expect(globe.calls, contains('league week 4 day 6'));
  });

  testWidgets('Reduce Motion changes the week with no count', (tester) async {
    await start(tester, reduceMotion: true);
    await game.selectWeek(2);
    await tester.pump();
    await tester.pump();
    // The digits cross-fade in place: no column moves.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FractionalTranslation), findsWidgets);
    for (final moved in tester.widgetList<FractionalTranslation>(
      find.descendant(
        of: find.byType(ScoreBar),
        matching: find.byType(FractionalTranslation),
      ),
    )) {
      expect(moved.translation, Offset.zero);
    }
    await tester.pumpAndSettle();
    expect(find.text('62.2'), findsOneWidget);
    expect(find.text('86.1'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('−23.9'), findsOneWidget);
    // Week 2 is from the archive: totals, and no day bars to draw.
    game.openCity('New Orleans');
    await tester.pumpAndSettle();
    expect(find.text('3.10 in of rain, so 31.0 points.'), findsOneWidget);
    expect(find.byType(DayBars), findsNothing);
  });

  testWidgets('Monday morning starts at 0.0 in lineup order', (tester) async {
    await start(tester, state: 'monday');
    expect(find.text('0.0').hitTestable(), findsAtLeastNWidgets(2));
    expect(find.textContaining('+').hitTestable(), findsNothing);
    final first = tester.widget<WeekRow>(find.byType(WeekRow).first);
    expect(first.mine.name, 'New Orleans');
    expect(first.started, isFalse);
  });

  testWidgets('My cities: a tap picks a city, a second tap exchanges', (
    tester,
  ) async {
    await start(tester);
    await tab(tester, 'My cities');
    // The list covers the globe.
    await tester.tapAt(const Offset(300, 80));
    await tester.tapAt(const Offset(195, 745));
    expect(globeTaps, 0);
    expect(find.text('Next week'), findsOneWidget);
    expect(find.text('Choose by Mon 12 PM'), findsOneWidget);
    expect(find.text('Counts next week (7)'), findsOneWidget);
    expect(find.text('Sits out (1)'), findsOneWidget);
    expect(find.text('Big snow Tue'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(find.text('Free cities (8)'), findsOneWidget);

    Finder name(String city) =>
        find.descendant(of: find.byType(CityRow), matching: find.text(city));
    CityRow row(String city) => tester.widget<CityRow>(
      find.ancestor(of: name(city), matching: find.byType(CityRow)),
    );

    await tester.tap(name('Denver'));
    await tester.pumpAndSettle();
    expect(row('Denver').picked, isTrue);
    // Miami cannot score snow: nothing changes, and the reason shows.
    await tester.tap(name('Miami'));
    await tester.pumpAndSettle();
    expect(find.text('Miami can’t score snow'), findsOneWidget);
    expect(row('Denver').slot, Slot.snow);
    expect(find.text('Saved'), findsNothing);

    await tester.tap(name('New Orleans'));
    await tester.pumpAndSettle();
    await tester.tap(name('Miami'));
    await tester.pumpAndSettle();
    expect(row('Miami').slot, Slot.rain);
    expect(row('New Orleans').slot, Slot.bench);
    expect(find.text('Saved'), findsOneWidget);
    // Two cities in the same kind of place have nothing to exchange: the
    // pick moves, and nothing was saved.
    await tester.tap(name('Buffalo'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    await tester.tap(name('Denver'));
    await tester.pumpAndSettle();
    expect(row('Denver').picked, isTrue);
    expect(row('Buffalo').picked, isFalse);
    expect(find.text('Saved'), findsNothing);
    expect(find.text('Miami can’t score snow'), findsNothing);
    // This week's score does not move.
    expect(game.league!.home.score, closeTo(106.9, 0.001));
  });

  testWidgets('My cities: the best lineup takes one tap', (tester) async {
    await start(tester);
    await tab(tester, 'My cities');
    expect(
      find.text('Best lineup: Miami in, New Orleans out', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Use it'));
    await tester.pumpAndSettle();
    expect(find.text('Use it'), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    expect(game.league!.next['New Orleans'], Slot.bench);
    expect(game.league!.bestLineup, isNull);
  });

  testWidgets('a free city swaps in for the weakest, and Undo puts it back', (
    tester,
  ) async {
    await start(tester);
    await tab(tester, 'My cities');
    await tester.tap(find.text('Free cities (8)'));
    await tester.pumpAndSettle();
    expect(find.text('See all 72 cities'), findsOneWidget);
    expect(find.text('St. Louis'), findsOneWidget);
    expect(find.text('27.6'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Swap in St. Louis'));
    await tester.pumpAndSettle();
    expect(find.text('Swap out'), findsOneWidget);
    // The same number as on the list.
    expect(find.text('27.6'), findsNWidgets(2));
    // The weakest of my cities is chosen already.
    expect(game.league!.weakest, 'New Orleans');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Swap out'), findsNothing);
    expect(game.league!.next.containsKey('St. Louis'), isFalse);

    await tester.tap(find.bySemanticsLabel('Swap in St. Louis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Swap'));
    await tester.pumpAndSettle();
    // Back on My cities, with the change named and an Undo.
    expect(find.text('Next week'), findsOneWidget);
    expect(find.text('St. Louis in, New Orleans out'), findsOneWidget);
    // St. Louis is in the place the best lineup gives it, not in the rain
    // place of the city that went out.
    final before = Map.of(game.league!.next);
    expect(before['St. Louis'], Slot.temperature);
    expect(game.best, isNull);
    expect(find.text('Saved'), findsOneWidget);

    // A city picked before Undo does not stay picked: it can be gone.
    await tester.tap(
      find.descendant(
        of: find.byType(CityRow),
        matching: find.text('St. Louis'),
      ),
    );
    await tester.pumpAndSettle();
    expect(game.picked, 'St. Louis');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(game.picked, isNull);
    expect(game.league!.next.containsKey('St. Louis'), isFalse);
    // Undo puts back the whole lineup from before the swap.
    expect(game.league!.next['New Orleans'], Slot.rain);
    expect(game.league!.next['Denver'], Slot.snow);
    expect(game.league!.next['Miami'], Slot.bench);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('all 72 cities say who holds each', (tester) async {
    await start(tester);
    await tab(tester, 'My cities');
    await tester.tap(find.text('Free cities (8)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all 72 cities'));
    await tester.pumpAndSettle();
    expect(find.text('All cities (72)'), findsOneWidget);
    expect(find.text('Albuquerque'), findsOneWidget);
    expect(find.text('Fog Machine'), findsWidgets);
    // Back goes to the free cities, then to My cities.
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Free cities (8)'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Next week'), findsOneWidget);
  });

  testWidgets('League: the table, last week, the other games', (tester) async {
    await start(tester);
    await tab(tester, 'League');
    expect(find.text('WON–LOST'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('Lake Effect Mob'), findsOneWidget);
    expect(find.text('2–1'), findsOneWidget);
    expect(find.text('This week’s other games'), findsOneWidget);
    expect(
      find.text('Last week: You won 51.0–42.9', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel(RegExp('^Last week')));
    await tester.pumpAndSettle();
    expect(find.text('You won.'), findsOneWidget);
    expect(find.text('Seattle '), findsOneWidget);
    expect(find.text('You are 3rd of 8'), findsOneWidget);
    await tester.tap(find.text('Choose next week’s cities'));
    await tester.pumpAndSettle();
    expect(game.tab, GameTab.cities);
    expect(find.text('Next week'), findsOneWidget);

    await tab(tester, 'League');
    // One page says how the game works: it opens from League too, and
    // goes back there.
    await tester.tap(find.text('How scoring works'));
    await tester.pumpAndSettle();
    expect(find.text('You have 8 cities'), findsOneWidget);
    expect(find.text('How to play'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('WON–LOST'), findsOneWidget);
  });

  testWidgets('Settings shows the other moments of the sample week', (
    tester,
  ) async {
    await start(tester);
    await tab(tester, 'League');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wednesday'));
    await tester.pumpAndSettle();
    expect(game.tab, GameTab.week);
    expect(find.text('+16.2'), findsOneWidget);
    expect(globe.metric, Metric.temperature);

    // Monday opens on last week's result, with the tab bar.
    await tab(tester, 'League');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monday morning'));
    await tester.pumpAndSettle();
    expect(find.text('You won.'), findsOneWidget);
    await tab(tester, 'This week');
    expect(find.text('0.0').hitTestable(), findsAtLeastNWidgets(2));
    expect(find.textContaining('+').hitTestable(), findsNothing);
  });

  testWidgets('Pick your 8: eight turns, no tab bar', (tester) async {
    await start(tester);
    await tab(tester, 'League');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick your 8'));
    await tester.pumpAndSettle();
    expect(find.text('Your turn'), findsOneWidget);
    expect(find.text('PICK 1 OF 8'), findsOneWidget);
    expect(find.text('Pick a city'), findsOneWidget);
    expect(find.bySemanticsLabel('My cities').hitTestable(), findsNothing);

    final picked = <String>{};
    for (var turn = 1; turn <= 8; turn++) {
      expect(find.text('PICK $turn OF 8'), findsOneWidget);
      // The best city left is first, and no city comes back.
      final first = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const ValueKey('cities-left')),
              matching: find.byType(Text),
            )
            .first,
      );
      final name = first.data!;
      expect(picked.add(name), isTrue);
      await tester.tap(find.text(name).last);
      await tester.pump();
      await tester.tap(find.text('Pick $name'));
      await tester.pump();
      if (turn < 8) expect(find.textContaining('is picking…'), findsOne);
      // The seven other teams pick, one after the other.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
    expect(find.text('Your 8 cities'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(game.page, isNull);
  });

  testWidgets('labels show for each team’s best city and the selection', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(CityLabel), findsNothing);
    anchor();
    await tester.pumpAndSettle();
    expect(find.byType(CityLabel), findsNWidgets(2));
    final labels = find.byType(CityLabel);
    expect(
      find.descendant(of: labels, matching: find.text('Buffalo')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: labels, matching: find.text('Bangor')),
      findsOneWidget,
    );

    // A label is a control: it opens its city.
    await tester.tap(
      find.descendant(of: labels, matching: find.text('Bangor')),
    );
    await tester.pumpAndSettle();
    expect(game.city, 'Bangor');
    // The open city's amount sits at its bar.
    expect(find.byType(BarCallout), findsOneWidget);
  });

  testWidgets('with labels on screen the globe still gets taps and pans', (
    tester,
  ) async {
    await start(tester);
    anchor();
    await tester.pumpAndSettle();
    expect(find.byType(CityLabel), findsNWidgets(2));

    // Everywhere on the map that is not a pill: over bars, beside a pill,
    // on a pointer line, in open space.
    final pills = [
      for (final label in find.byType(CityLabel).evaluate())
        tester.getRect(find.byWidget(label.widget)),
    ];
    var expected = 0;
    for (var y = 290.0; y <= rowsTop - 6; y += 17) {
      for (var x = 12.0; x <= 380; x += 46) {
        final at = Offset(x, y);
        if (pills.any((pill) => pill.inflate(2).contains(at))) continue;
        await tester.tapAt(at);
        expected++;
      }
    }
    expect(expected, greaterThan(50));
    expect(globeTaps, expected);

    await tester.dragFrom(const Offset(60, 420), const Offset(100, 0));
    await tester.dragFrom(const Offset(300, 320), const Offset(-80, 60));
    expect(globePans, greaterThan(0));
    expect(game.city, isNull);

    // The same holds above an open card, with its callout on screen.
    globe.tap('Buffalo');
    await tester.pumpAndSettle();
    final before = globeTaps;
    for (final at in const [
      Offset(140, 200),
      Offset(200, 300),
      Offset(350, 380),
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
        find.ancestor(
          of: find.descendant(
            of: find.byType(CityLabel),
            matching: find.text(name),
          ),
          matching: find.byType(CityLabel),
        ),
      );
      return Rect.fromLTRB(
        target.left,
        target.top + 9,
        target.right,
        target.bottom - 9,
      );
    }

    // Buffalo has a roof right above it and one to its right.
    globe.anchors = {
      'Buffalo': const Offset(200, 350),
      'Bangor': const Offset(335, 384),
      'Chicago': const Offset(200, 322),
      'Seattle': const Offset(262, 342),
    };
    globe.tap(null);
    await tester.pumpAndSettle();
    final label = pill('Buffalo');
    for (final roof in [const Offset(200, 322), const Offset(262, 342)]) {
      expect(label.inflate(8).contains(roof), isFalse, reason: '$label $roof');
    }
    expect(label.overlaps(pill('Bangor')), isFalse);
    expect(label.left, greaterThanOrEqualTo(8));
  });

  // The real widgets over a capture of the globe, for the side by side
  // images in docs/screens. Run tool/compare-boards.sh.
  final renders = Platform.environment['SCREENS_RENDER'];
  for (final (name, capture, top, open) in [
    ('week', 'bars-overview.jpg', 60.0, null),
    ('city', 'bars-skyline.jpg', -40.0, 'New Orleans'),
    ('cities', null, 0.0, 'My cities'),
    ('league', null, 0.0, 'League'),
  ]) {
    testWidgets('golden: $name', (tester) async {
      Widget? background;
      if (renders != null && capture != null) {
        final image = FileImage(File('docs/captures/$capture'));
        await tester.runAsync(() async {
          final stream = image.resolve(ImageConfiguration.empty);
          var loaded = false;
          stream.addListener(ImageStreamListener((_, _) => loaded = true));
          while (!loaded) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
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
      if (open != null && capture != null) {
        globe.tap(open);
        await tester.pumpAndSettle();
      } else if (open != null) {
        await tab(tester, open);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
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
