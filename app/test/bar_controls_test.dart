import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:fantasy_weather/globe/bar_sample.dart';
import 'package:fantasy_weather/globe/chrome.dart';
import 'package:fantasy_weather/globe/controller.dart';
import 'package:fantasy_weather/globe/effect.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sample = BarSample.decode(
    File('assets/draft/city-bars.json').readAsStringSync(),
  );

  test('the layer is opt-in and independent of city dots and live feeds', () {
    final globe = GlobeController()..bars = sample;
    addTearDown(globe.dispose);
    expect(globe.showingBars, isFalse);
    globe.toggle(Effect.cities, false);
    globe.toggle(Effect.cityBars, true);
    expect(globe.showingBars, isTrue);
    expect(globe.effects, isNot(contains(Effect.cities)));
    expect(globe.observations.values.every((v) => v.time.isUtc), isTrue);
    expect(globe.metric, BarMetric.rain);
    expect(globe.period, BarPeriod.week);
  });

  test(
    'signed temperature preserves both directions and a dry week is real',
    () {
      expect(const BarReading(41.2, 29.54, 6).signedTemperature, '+11.7°F');
      expect(const BarReading(51.8, 55.26, 6).signedTemperature, '−3.5°F');
      expect(const BarReading(30, 30.01, 6).signedTemperature, '0.0°F');
      expect(sample.reading('Phoenix', BarMetric.snow, BarPeriod.week), isNull);
      expect(sample.reading('Unknown', BarMetric.rain, BarPeriod.week), isNull);
      expect(const BarReading(0, 0, 6).amount(BarMetric.rain, 0), '0.00 in');
    },
  );

  for (final size in const [
    Size(393, 852),
    Size(320, 568),
    Size(852, 393),
    Size(1280, 800),
  ]) {
    testWidgets('city comparison, period and metric at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final globe = GlobeController()
        ..bars = sample
        ..displayName = 'Fantasy Snowfall';
      addTearDown(globe.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: ListenableBuilder(
            listenable: globe,
            builder: (context, _) => GlobeChrome(globe: globe),
          ),
        ),
      );
      expect(find.text('Rain'), findsNothing);
      await tester.tap(find.byIcon(CupertinoIcons.layers));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('City bars'));
      await tester.tap(find.text('City bars'));
      await tester.pumpAndSettle();
      expect(globe.showingBars, isTrue);
      await tester.tap(find.byIcon(CupertinoIcons.xmark).first);
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.building_2_fill), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      await tester.tap(find.text('Season'));
      await tester.pumpAndSettle();
      expect(globe.period, BarPeriod.season);
      globe.selected = 2;
      await tester.tap(find.text('Snow'));
      await tester.pumpAndSettle();
      expect(globe.metric, BarMetric.snow);
      expect(find.text('No comparison available'), findsOneWidget);
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(globe.period, BarPeriod.week);
      await tester.tap(find.text('Temp'));
      await tester.pumpAndSettle();
      expect(globe.metric, BarMetric.temperature);
      expect(find.text(globe.reading!.signedTemperature), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
