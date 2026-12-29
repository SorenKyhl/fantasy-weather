import 'package:fantasy_weather/game/this_week.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Widget wide(Widget child) => inApp(SizedBox(width: 358, child: child));

  testWidgets('the score block says who leads, in words', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wide(ScoreBlock(sampleLeague(), onTapScores: () => taps++)),
    );
    expect(find.text('You lead by 2.3', findRichText: true), findsOneWidget);
    expect(find.text('106.9'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Dew Point Dynasty'), findsOneWidget);
    expect(find.text('104.6'), findsOneWidget);
    // No odds and no projection on the first screen.
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('Projected'), findsNothing);
    expect(tester.getSize(find.byType(ScoreBlock)).height, 126);

    // The scores are the control. The verdict is not.
    await tester.tap(find.text('106.9'));
    expect(taps, 1);
    await tester.tap(
      find.text('You lead by 2.3', findRichText: true),
      warnIfMissed: false,
    );
    expect(taps, 1);
    expect(
      find.bySemanticsLabel('You 106.9, Dew Point Dynasty 104.6'),
      findsOneWidget,
    );
  });

  testWidgets('behind and tied have their own words', (tester) async {
    await tester.pumpWidget(
      wide(ScoreBlock(sampleLeague(you: 'dew-point-dynasty'))),
    );
    expect(find.text('You trail by 2.3', findRichText: true), findsOneWidget);
    expect(find.text('Lake Effect Mob'), findsOneWidget);

    await tester.pumpWidget(wide(ScoreBlock(sampleLeague(state: 'monday'))));
    expect(find.text('Tied at 0.0', findRichText: true), findsOneWidget);
    expect(find.text('0.0'), findsNWidgets(2));
  });

  testWidgets('the guess gives both finals and the chance', (tester) async {
    await tester.pumpWidget(wide(GuessCard(sampleLeague())));
    expect(find.text('THE APP’S GUESS'), findsOneWidget);
    expect(
      find.text('You finish 109.6, they finish 111.3.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('43% chance you win.'), findsOneWidget);
  });

  testWidgets('the moment line follows the week', (tester) async {
    await tester.pumpWidget(wide(MomentLine(sampleLeague(state: 'monday'))));
    expect(
      find.text('Your cities and theirs', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('pts'), findsNothing);

    await tester.pumpWidget(wide(MomentLine(sampleLeague(state: 'midweek'))));
    expect(find.text('Chicago leads your cities'), findsOneWidget);
    expect(find.text('32.0 pts'), findsOneWidget);

    await tester.pumpWidget(wide(MomentLine(sampleLeague())));
    expect(find.text('Portland can still change it'), findsOneWidget);
    expect(find.text('16.0 pts'), findsOneWidget);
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
    expect(find.text('0.0'), findsNWidgets(2));
  });
}
