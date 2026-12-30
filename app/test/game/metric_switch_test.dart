import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Color fill(WidgetTester tester, Metric? metric) {
    final box = tester.widget<AnimatedContainer>(
      find.byKey(ValueKey('metric-${metric?.name ?? 'all'}')),
    );
    return (box.decoration! as BoxDecoration).color!;
  }

  testWidgets('a tap sends the metric to the globe and moves the fill', (
    tester,
  ) async {
    final globe = FakeGlobe();
    final game = GameController(repository: sampleRepository(), globe: globe);
    await tester.pumpWidget(
      inApp(
        ListenableBuilder(
          listenable: game,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MetricSwitch(metric: game.filter, onChanged: game.setFilter),
              BarLegend(game.filter),
            ],
          ),
        ),
      ),
    );
    // The league arrives with no filter: "All" is chosen.
    await tester.pumpAndSettle();
    expect(globe.calls, ['league week 4 day 6 at once', 'metric snow']);
    expect(fill(tester, null), Ink.text);
    expect(fill(tester, Metric.snow).a, 0);
    globe.calls.clear();

    await tester.tap(find.text('Rain'));
    await tester.pumpAndSettle();
    expect(globe.calls, ['filter rain']);
    expect(fill(tester, Metric.rain), Ink.metric(Metric.rain));
    expect(fill(tester, null).a, 0);

    await tester.tap(find.text('Temp'));
    await tester.pumpAndSettle();
    expect(globe.calls, ['filter rain', 'filter temperature']);
    expect(fill(tester, Metric.temperature), const Color(0xffff8e6b));

    // The same choice again asks nothing of the globe.
    await tester.tap(find.text('Temp'));
    await tester.pump();
    expect(globe.calls, hasLength(2));

    // The switch is 48 high and each segment takes touches over all of it.
    expect(tester.getSize(find.byType(MetricSwitch)).height, 48);
    final top = tester.getRect(find.byType(MetricSwitch)).top;
    await tester.tapAt(Offset(tester.getCenter(find.text('Rain')).dx, top + 1));
    await tester.pumpAndSettle();
    expect(globe.calls.last, 'filter rain');
    await tester.tapAt(
      Offset(tester.getCenter(find.text('Snow')).dx, top + 47),
    );
    await tester.pumpAndSettle();
    expect(globe.calls.last, 'filter snow');
    game.dispose();
  });
}
