import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/home.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Color fill(WidgetTester tester, Metric metric) {
    final box = tester.widget<AnimatedContainer>(
      find.byKey(ValueKey('metric-${metric.name}')),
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
              MetricSwitch(metric: game.metric, onChanged: game.setMetric),
              BarLegend(game.metric),
            ],
          ),
        ),
      ),
    );
    // The league arrives and the bars take the weather of my best city.
    await tester.pumpAndSettle();
    expect(globe.calls, ['metric snow']);
    expect(fill(tester, Metric.snow), Ink.metric(Metric.snow));
    expect(fill(tester, Metric.rain).a, 0);
    globe.calls.clear();

    await tester.tap(find.text('Rain'));
    await tester.pumpAndSettle();
    expect(globe.calls, ['metric rain']);
    expect(fill(tester, Metric.rain), Ink.metric(Metric.rain));
    expect(fill(tester, Metric.snow).a, 0);

    await tester.tap(find.text('Temp'));
    await tester.pumpAndSettle();
    expect(globe.calls, ['metric rain', 'metric temperature']);
    expect(fill(tester, Metric.temperature), const Color(0xffff8e6b));

    // The same metric again asks nothing of the globe.
    await tester.tap(find.text('Temp'));
    await tester.pump();
    expect(globe.calls, hasLength(2));

    // The switch is 48 high and each segment takes touches over all of it.
    expect(tester.getSize(find.byType(MetricSwitch)).height, 48);
    final top = tester.getRect(find.byType(MetricSwitch)).top;
    await tester.tapAt(Offset(tester.getCenter(find.text('Rain')).dx, top + 1));
    await tester.pumpAndSettle();
    expect(globe.calls.last, 'metric rain');
    await tester.tapAt(
      Offset(tester.getCenter(find.text('Snow')).dx, top + 47),
    );
    await tester.pumpAndSettle();
    expect(globe.calls.last, 'metric snow');
    game.dispose();
  });

  testWidgets('follows a metric the globe reports', (tester) async {
    final globe = FakeGlobe();
    final game = GameController(repository: sampleRepository(), globe: globe);
    await tester.pumpWidget(
      inApp(
        ListenableBuilder(
          listenable: game,
          builder: (context, _) =>
              MetricSwitch(metric: game.metric, onChanged: game.setMetric),
        ),
      ),
    );
    globe.metric = Metric.temperature;
    globe.tap(null);
    await tester.pumpAndSettle();
    expect(fill(tester, Metric.temperature), Ink.metric(Metric.temperature));
    game.dispose();
  });
}
