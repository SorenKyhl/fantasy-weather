import 'package:fantasy_weather/game/home.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('shows both teams, the odds and the status', (tester) async {
    final league = sampleLeague();
    await tester.pumpWidget(
      inApp(SizedBox(width: 358, child: MatchupCard(league))),
    );
    expect(find.text('Lake Effect Mob'), findsOneWidget);
    expect(find.text('Dew Point Dynasty'), findsOneWidget);
    expect(find.text('106.9'), findsOneWidget);
    expect(find.text('104.6'), findsOneWidget);
    expect(find.text('43% to win'), findsOneWidget);
    expect(find.text('Up 2.3 · projected 109.6–111.3'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The board's card is 118 points high.
    expect(tester.getSize(find.byType(MatchupCard)), const Size(358, 118));
    final bar = tester.widget<FractionallySizedBox>(
      find.byKey(const ValueKey('win-bar')),
    );
    expect(bar.widthFactor, 0.43);
  });

  testWidgets('says Down when behind', (tester) async {
    final league = sampleLeague();
    final buffalo = league.home.city('Buffalo')!;
    final behind = league.withHome(
      league.home.withCity(buffalo.withSlot(Slot.bench)),
    );
    await tester.pumpWidget(
      inApp(SizedBox(width: 358, child: MatchupCard(behind))),
    );
    expect(find.text('70.4'), findsOneWidget);
    expect(find.textContaining('Down 34.2 · projected '), findsOneWidget);
    expect(behind.winChance, lessThan(43));
  });

  testWidgets('long names and large text do not overflow', (tester) async {
    await tester.pumpWidget(
      inApp(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.3),
          ),
          child: SizedBox(width: 288, child: MatchupCard(sampleLeague())),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  test('top movers are the starters furthest from projection', () {
    final home = sampleLeague().home;
    expect(
      [for (final c in topMovers(home, Metric.rain)) c.name],
      ['San Antonio', 'New Orleans'],
    );
    expect(
      [for (final c in topMovers(home, Metric.snow)) c.name],
      ['Buffalo', 'Denver'],
    );
  });
}
