import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void _none() {}

void main() {
  setUpAll(loadFonts);

  Widget wide(Widget child) => inApp(SizedBox(width: 358, child: child));

  const chip = ChipButton(
    'Week 4',
    id: 'test.chip',
    label: 'Week 4, choose a week',
    menu: true,
    onTap: _none,
  );

  Color colorOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  testWidgets('the score bar shows the lead with no sentence', (tester) async {
    final taps = <bool>[];
    await tester.pumpWidget(
      wide(
        ScoreBar(
          mine: 106.9,
          theirs: 104.6,
          opponent: 'Dew Point Dynasty',
          center: chip,
          onTapScores: (mine, _) => taps.add(mine),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ScoreBar)).height, 82);
    // Mine is left, with the lead beside it. The leader is bright.
    expect(find.text('+2.3'), findsOneWidget);
    expect(colorOf(tester, '106.9'), Ink.text);
    expect(colorOf(tester, '104.6'), Ink.soft);
    expect(
      tester.getCenter(find.text('106.9')).dx,
      lessThan(tester.getCenter(find.text('104.6')).dx),
    );
    // The two scores sit on one baseline, and the name fits in full.
    expect(
      tester.getBottomLeft(find.text('106.9')).dy,
      tester.getBottomLeft(find.text('104.6')).dy,
    );
    final name = tester.renderObject<RenderParagraph>(
      find.text('Dew Point Dynasty'),
    );
    expect(name.didExceedMaxLines, isFalse);
    // No sentence, no odds, no league name on the first screen.
    expect(find.textContaining('lead by'), findsNothing);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('Fisher Hall'), findsNothing);

    // The scores are the control, with a 44-point target. "You" is not.
    // Each says whose it is.
    await tester.tap(find.text('106.9'), warnIfMissed: false);
    await tester.tap(find.text('104.6'), warnIfMissed: false);
    expect(taps, [true, false]);
    await tester.tap(find.text('You'), warnIfMissed: false);
    expect(taps, hasLength(2));
    expect(tester.getSize(find.bySemanticsLabel('You 106.9')).height, 44);
  });

  testWidgets('behind and tied', (tester) async {
    await tester.pumpWidget(
      wide(
        const ScoreBar(
          mine: 98.2,
          theirs: 104.6,
          opponent: 'Dew Point Dynasty',
          center: chip,
        ),
      ),
    );
    // A true minus sign, and the other team is the bright one.
    expect(find.text('−6.4'), findsOneWidget);
    expect(colorOf(tester, '98.2'), Ink.soft);
    expect(colorOf(tester, '104.6'), Ink.text);
    expect(colorOf(tester, 'Dew Point Dynasty'), Ink.text);

    await tester.pumpWidget(
      wide(
        const ScoreBar(
          mine: 0,
          theirs: 0,
          opponent: 'Dew Point Dynasty',
          center: chip,
        ),
      ),
    );
    // The scores count to the new numbers.
    await tester.pumpAndSettle();
    expect(find.text('0.0'), findsNWidgets(2));
    // Tied: no lead beside my score.
    expect(find.textContaining('+'), findsNothing);
    expect(find.textContaining('−'), findsNothing);
  });

  testWidgets('the guess gives both finals and the chance', (tester) async {
    await tester.pumpWidget(wide(GuessCard(sampleLeague(), caret: 36)));
    expect(find.text('PROJECTED'), findsOneWidget);
    expect(
      find.text('You finish 109.6, they finish 111.3.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('43% chance you win.'), findsOneWidget);
  });

  testWidgets('a row opens my city on the left and theirs on the right', (
    tester,
  ) async {
    final league = sampleLeague();
    final opened = <String>[];
    final (mine, theirs) = league.rows.firstWhere(
      (row) => row.$1.name == 'San Antonio',
    );
    await tester.pumpWidget(
      wide(
        WeekRow(mine: mine, theirs: theirs, started: true, onCity: opened.add),
      ),
    );
    expect(find.text('2.0'), findsOneWidget);
    expect(find.text('42.0'), findsOneWidget);
    // The column between two cities has room for the short word only.
    expect(find.text('ANY'), findsOneWidget);
    await tester.tap(find.text('San Antonio'));
    await tester.tap(find.text('Bangor'));
    await tester.tap(find.text('42.0'));
    expect(opened, ['San Antonio', 'Bangor', 'Bangor']);

    // Before the first report every score is 0.0.
    await tester.pumpWidget(
      wide(
        WeekRow(mine: mine, theirs: theirs, started: false, onCity: opened.add),
      ),
    );
    // The scores roll there.
    await tester.pumpAndSettle();
    expect(find.text('0.0'), findsNWidgets(2));
  });

  testWidgets('a row keeps the longest names whole, with each city’s toy', (
    tester,
  ) async {
    final league = sampleLeague();
    final (a, b) = league.rows.first;
    RosterCity named(RosterCity city, String name) => RosterCity(
      name: name,
      state: city.state,
      slot: city.slot,
      readings: city.readings,
    );
    // The list has 16 points at each side of a screen.
    for (final screen in [375.0, 390.0, 393.0, 430.0]) {
      await tester.pumpWidget(
        inApp(
          SizedBox(
            width: screen - 2 * Space.screen,
            child: WeekRow(
              mine: named(a, 'Oklahoma City'),
              theirs: named(b, 'Salt Lake City'),
              started: true,
              onCity: (_) {},
              onRow: _none,
            ),
          ),
        ),
      );
      for (final name in ['Oklahoma City', 'Salt Lake City']) {
        final line = tester.renderObject<RenderParagraph>(find.text(name));
        expect(line.didExceedMaxLines, isFalse, reason: '$name at $screen');
        expect(
          line.size.width,
          greaterThanOrEqualTo(
            line.getMaxIntrinsicWidth(double.infinity) - 0.5,
          ),
          reason: '$name at $screen',
        );
      }
      expect(find.byType(CityToy), findsNWidgets(2), reason: '$screen');
      expect(tester.takeException(), isNull, reason: '$screen');
      // The toys are at the outer edges, and the scores meet at the tag.
      final row = tester.getRect(find.byType(WeekRow));
      final toys = tester.widgetList<CityToy>(find.byType(CityToy)).toList();
      expect(tester.getRect(find.byWidget(toys.first)).left, row.left);
      expect(tester.getRect(find.byWidget(toys.last)).right, row.right);
    }
  });
}
