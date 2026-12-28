import 'package:fantasy_weather/game/city_sheet.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/sheet_motion.dart';
import 'package:fantasy_weather/game/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Widget sheet(
    League league,
    String name, {
    Metric fallback = Metric.rain,
    String? notice,
    VoidCallback? onStart,
    VoidCallback? onBench,
  }) {
    final mine = league.home.city(name) != null;
    final team = mine ? league.home : league.away;
    final city = team.city(name)!;
    return inApp(
      SizedBox(
        width: 390,
        height: CitySheet.contentHeight,
        child: CitySheet(
          city: city,
          team: team,
          mine: mine,
          metric: city.metricFor(fallback),
          day: league.day,
          notice: notice,
          onStart: onStart,
          onBench: onBench,
        ),
      ),
    );
  }

  Color tag(WidgetTester tester) =>
      (tester
                  .widget<Container>(find.byKey(const ValueKey('slot-tag')))
                  .decoration!
              as BoxDecoration)
          .color!;

  Color pointsColor(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('city-points')))
      .style!
      .color!;

  testWidgets('a rain starter shows the week against normal', (tester) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'New Orleans'));
    expect(find.text('New Orleans'), findsOneWidget);
    expect(find.text('RAIN'), findsOneWidget);
    expect(tag(tester), Ink.metric(Metric.rain));
    expect(find.text('Starting · Lake Effect Mob'), findsOneWidget);
    expect(find.text('27.0'), findsOneWidget);
    expect(pointsColor(tester), Ink.mint);
    expect(find.text('2.67 in'), findsOneWidget);
    expect(find.text('0.63 in'), findsOneWidget);
    expect(find.text('4.2×'), findsOneWidget);
    expect(find.text('10.3'), findsOneWidget);
    expect(find.text('Projected'), findsOneWidget);
    // Start carries the check while the city starts.
    expect(
      tester.getSemantics(find.bySemanticsLabel('Start')),
      isSemantics(isButton: true, isSelected: true, label: 'Start'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a snow starter with seven day letters', (tester) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'Buffalo'));
    expect(find.text('SNOW'), findsOneWidget);
    expect(find.text('36.5'), findsOneWidget);
    expect(find.text('7.3 in'), findsOneWidget);
    expect(find.text('3.2 in'), findsOneWidget);
    expect(find.text('2.3×'), findsOneWidget);
    for (final letter in ['M', 'W', 'F']) {
      expect(find.text(letter), findsOneWidget);
    }
    expect(find.text('T'), findsNWidgets(2));
    expect(find.text('S'), findsNWidgets(2));
  });

  testWidgets('temperature shows a signed departure', (tester) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'Phoenix'));
    expect(find.text('TEMP'), findsOneWidget);
    expect(find.text('51.8°F'), findsOneWidget);
    expect(find.text('55.3°F'), findsOneWidget);
    expect(find.text('−3.5°F'), findsOneWidget);
    expect(find.text('From normal'), findsOneWidget);
    expect(find.text('7.0'), findsOneWidget);
  });

  testWidgets('a flex city shows the category it scored', (tester) async {
    await tester.pumpWidget(
      sheet(sampleLeague(), 'San Antonio', fallback: Metric.snow),
    );
    expect(find.text('FLEX'), findsOneWidget);
    expect(tag(tester), Ink.metric(Metric.rain));
    expect(find.text('0.16 in'), findsOneWidget);
    expect(find.text('2.0'), findsOneWidget);
  });

  testWidgets('a bench city shows flex value that does not count', (
    tester,
  ) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'Miami'));
    expect(find.text('BENCH'), findsOneWidget);
    expect(tag(tester), Ink.line);
    expect(find.text('Bench · Lake Effect Mob'), findsOneWidget);
    expect(find.text('0.8'), findsOneWidget);
    expect(pointsColor(tester), Ink.soft);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Bench')),
      isSemantics(isButton: true, isSelected: true, label: 'Bench'),
    );
  });

  testWidgets('a zero normal has no ratio', (tester) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'Reno'));
    expect(find.text('0.3 in'), findsOneWidget);
    expect(find.text('0.0 in'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('an opponent city is neutral and has no lineup buttons', (
    tester,
  ) async {
    await tester.pumpWidget(sheet(sampleLeague(), 'Portland'));
    expect(find.text('Starting · Dew Point Dynasty'), findsOneWidget);
    expect(pointsColor(tester), Ink.text);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Bench'), findsNothing);
    expect(find.text('On Dew Point Dynasty'), findsOneWidget);
  });

  testWidgets('buttons call back and a refusal is said in words', (
    tester,
  ) async {
    final taps = <String>[];
    await tester.pumpWidget(
      sheet(
        sampleLeague(),
        'Miami',
        notice: 'Lineup full. Bench a starter first.',
        onStart: () => taps.add('start'),
        onBench: () => taps.add('bench'),
      ),
    );
    expect(find.text('Lineup full. Bench a starter first.'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.tap(find.text('Bench'));
    expect(taps, ['start', 'bench']);
    // Both targets are 54 high.
    expect(tester.getSize(find.bySemanticsLabel('Start')).height, 54);
  });

  group('sheet motion', () {
    test('the rubber band is continuous, soft and bounded', () {
      expect(rubberBand(0, 336), 0);
      // The first point past the limit moves a little more than half as far.
      expect(rubberBand(1, 336), closeTo(0.55, 0.01));
      expect(rubberBandSlope(0, 336), 0.55);
      var last = 0.0;
      for (var over = 10.0; over <= 2000; over += 10) {
        final shown = rubberBand(over, 336);
        expect(shown, greaterThan(last));
        expect(shown, lessThan(336));
        expect(rubberBandInverse(shown, 336), closeTo(over, 0.001));
        last = shown;
      }
    });

    testWidgets('follows the finger, resists past the top, springs to rest', (
      tester,
    ) async {
      final motion = SheetMotion(tester)..height = 336;
      var closing = 0;
      motion.onClosing = () => closing++;

      // Opening carries no step in speed. A spring's speed changes fastest
      // at the start: stiffness × distance × frame² = 320 × 336 / 120² = 7.5
      // points per frame. No frame may change the speed by more than that.
      motion.open();
      final path = <double>[];
      for (var i = 0; i < 180 && motion.position.isAnimating; i++) {
        await tester.pump(const Duration(microseconds: 8333));
        path.add(motion.position.value);
      }
      expect(motion.position.value, closeTo(336, 0.31));
      final speed = [
        for (var i = 1; i < path.length; i++) path[i] - path[i - 1],
      ];
      for (var i = 1; i < speed.length; i++) {
        expect(
          (speed[i] - speed[i - 1]).abs(),
          lessThan(7.6),
          reason: 'frame $i',
        );
      }
      // A soft landing: under two points past the rest point.
      expect(path.reduce((a, b) => a > b ? a : b), lessThan(338));

      // One to one below the top.
      motion.hold();
      motion.drag(100);
      expect(motion.position.value, closeTo(236, 0.31));
      // Past the top the sheet moves less than the finger.
      motion.drag(-300);
      expect(motion.position.value, greaterThan(336));
      expect(motion.position.value, lessThan(336 + 200 * 0.55));
      // Catching it again loses no travel.
      final before = motion.position.value;
      motion.hold();
      motion.drag(0);
      expect(motion.position.value, closeTo(before, 0.001));

      // Let go above the top: back to the rest point, still open.
      motion.release(0);
      await tester.pumpAndSettle();
      expect(motion.position.value, closeTo(336, 0.31));
      expect(motion.isOpen, isTrue);
      expect(closing, 0);

      // A short pull does not close it.
      motion.hold();
      motion.drag(90);
      motion.release(0);
      await tester.pumpAndSettle();
      expect(motion.isOpen, isTrue);

      // A flick down does, from near the top, and says so at once.
      motion.hold();
      motion.drag(40);
      motion.release(1400);
      expect(closing, 1);
      expect(motion.isOpen, isFalse);
      // The first frame after the release keeps the finger's speed.
      final from = motion.position.value;
      await tester.pump(const Duration(microseconds: 8333));
      await tester.pump(const Duration(microseconds: 8333));
      expect(from - motion.position.value, closeTo(1400 / 120, 2.5));
      await tester.pumpAndSettle();
      expect(motion.position.value, closeTo(0, 0.31));
      expect(motion.progress, 0);
      motion.dispose();
    });
  });
}
