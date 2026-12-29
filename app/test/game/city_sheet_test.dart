import 'package:fantasy_weather/game/city_sheet.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Future<void> show(
    WidgetTester tester,
    String name, {
    String state = 'sunday',
  }) async {
    final league = sampleLeague(state: state);
    final mine = league.home.city(name) != null;
    final city = league.home.city(name) ?? league.away.city(name)!;
    await tester.pumpWidget(
      inApp(
        SizedBox(
          width: 390,
          height: CitySheet.contentHeight,
          child: CitySheet(
            league: league,
            city: city,
            mine: mine,
            metric: city.metricFor(Metric.rain),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('a rain city: points, the reason, three cells, the finish', (
    tester,
  ) async {
    await show(tester, 'New Orleans');
    expect(find.text('New Orleans'), findsOneWidget);
    expect(find.text('RAIN'), findsOneWidget);
    expect(find.text('27.0'), findsOneWidget);
    // The reason is the scorer's rule: points come from the amount.
    expect(find.text('2.67 in of rain, so 27.0 points.'), findsOneWidget);
    expect(find.text('2.67 in'), findsOneWidget);
    expect(find.text('0.63 in'), findsOneWidget);
    expect(find.text('4.2'), findsOneWidget);
    expect(find.text('× normal'), findsOneWidget);
    // The expected final has the name it has on This week.
    expect(find.text('The app’s guess'), findsOneWidget);
    expect(find.text('28.3'), findsOneWidget);
    // The lineup is locked for the week: no buttons here.
    expect(find.text('Start'), findsNothing);
    expect(find.text('Bench'), findsNothing);
    expect(find.textContaining('city'), findsNothing);
  });

  testWidgets('a tap on the tag explains the place in one sentence', (
    tester,
  ) async {
    await show(tester, 'New Orleans');
    await tester.tap(find.text('RAIN'));
    await tester.pump();
    expect(find.text('Rain: 1 point for each 0.1 in.'), findsOneWidget);
    expect(find.text('2.67 in of rain, so 27.0 points.'), findsNothing);
    await tester.tap(find.text('RAIN'));
    await tester.pump();
    expect(find.text('2.67 in of rain, so 27.0 points.'), findsOneWidget);

    await show(tester, 'Buffalo');
    expect(find.text('7.3 in of snow, so 36.5 points.'), findsOneWidget);
    await tester.tap(find.text('SNOW'));
    await tester.pump();
    expect(find.text('Snow: 1 point for each 0.2 in.'), findsOneWidget);

    await show(tester, 'San Antonio');
    await tester.tap(find.text('ANY WEATHER'));
    await tester.pump();
    expect(
      find.text('Any weather: this place takes the city’s best weather type.'),
      findsOneWidget,
    );
  });

  testWidgets('temperature counts the distance from normal', (tester) async {
    await show(tester, 'Sioux Falls');
    expect(
      find.text('9.6°F warmer than normal, so 19.2 points.'),
      findsOneWidget,
    );
    expect(find.text('+9.6°F'), findsOneWidget);
    expect(find.text('vs normal'), findsOneWidget);
    // Their city says whose it is.
    expect(find.text('Dew Point Dynasty’s city'), findsOneWidget);
    await tester.tap(find.text('TEMP'));
    await tester.pump();
    expect(
      find.text('Temp: 1 point for each 0.5°F from normal, warm or cold.'),
      findsOneWidget,
    );
  });

  testWidgets('a city that sits out has no points and says so', (tester) async {
    await show(tester, 'Miami');
    expect(find.text('SITS OUT'), findsOneWidget);
    expect(find.text('Sits out this week'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('The app’s guess'), findsNothing);
  });

  testWidgets('before the first report it says so', (tester) async {
    await show(tester, 'Buffalo', state: 'monday');
    expect(find.text('No reports yet'), findsOneWidget);
  });

  testWidgets('day bars: a bar, a flat line, a dashed outline', (tester) async {
    await tester.pumpWidget(
      inApp(
        const SizedBox(
          width: 350,
          child: DayBars(
            metric: Metric.rain,
            daily: [0, 2.65, 0.02, 0, 0, 0, null],
            normal: 0.63,
            today: 6,
          ),
        ),
      ),
    );
    expect(find.byType(CustomPaint), findsOneWidget);
    expect(find.text('S'), findsNWidgets(2));
  });
}
