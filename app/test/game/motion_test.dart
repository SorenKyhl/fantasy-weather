// What moves, and what the phone's motor says. Each test stops in the
// middle of a change and reads the frame: a value there must be between
// the old one and the new one, never at the new one already. A test can
// catch a jump in the parts it names here. It cannot find a new part that
// somebody adds later with no animation: the review of a change does that.
import 'package:fantasy_weather/game/design/design.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void _none() {}

void main() {
  setUpAll(loadFonts);

  Widget wide(Widget child) => inApp(SizedBox(width: 358, child: child));
  const half = Duration(milliseconds: 100);

  Widget bar(double mine, double theirs) => wide(
    ScoreBar(
      mine: mine,
      theirs: theirs,
      opponent: 'Dew Point Dynasty',
      center: const SizedBox.shrink(),
    ),
  );

  testWidgets('a score rolls digit by digit, the way the number goes', (
    tester,
  ) async {
    await tester.pumpWidget(bar(106.9, 104.6));
    final mine = find.byType(CountText).first;
    Iterable<FractionalTranslation> moved() =>
        tester.widgetList<FractionalTranslation>(
          find.descendant(
            of: mine,
            matching: find.byType(FractionalTranslation),
          ),
        );
    await tester.pumpWidget(bar(108.2, 104.6));
    await tester.pump(half);
    // "106.9" to "108.2": the hundreds, the tens and the point stay. Two
    // columns roll, each with the old digit and the new one.
    expect(moved(), hasLength(4));
    // Up: the new digit comes from below.
    expect(moved().first.translation.dy, inExclusiveRange(0, 1));
    expect(moved().elementAt(1).translation.dy, inExclusiveRange(-1, 0));
    await tester.pumpAndSettle();
    expect(find.text('108.2'), findsOneWidget);

    // Down: from above.
    await tester.pumpWidget(bar(99.5, 104.6));
    await tester.pump(half);
    expect(moved().first.translation.dy, inExclusiveRange(-1, 0));
    // One digit less: the width is on its way, not there.
    final width = tester.getSize(mine).width;
    await tester.pumpAndSettle();
    expect(find.text('99.5'), findsOneWidget);
    expect(width, greaterThan(tester.getSize(mine).width));
  });

  testWidgets('the lead, the colours and the share bar move with the scores', (
    tester,
  ) async {
    await tester.pumpWidget(bar(106.9, 104.6));
    final lead = find.byType(CountText).at(1);
    // The lead sits under the point where the two lines meet.
    double split() => tester.getCenter(lead).dx;
    final leadWidth = tester.getSize(lead).width, before = split();
    expect(
      tester.widget<Text>(find.text('+2.3')).style!.color,
      Ink.accentBright,
    );
    expect(leadWidth, greaterThan(0));

    // Behind by a long way: a longer lead, in another colour, and my share
    // of the bar gets shorter.
    await tester.pumpWidget(bar(40, 104.6));
    await tester.pump(half);
    expect(split(), lessThan(before));
    final mid = split();
    final colour = tester
        .widget<Text>(
          find.descendant(of: lead, matching: find.byType(Text)).first,
        )
        .style!
        .color;
    expect(colour, isNot(Ink.accentBright));
    expect(colour, isNot(Ink.soft));
    await tester.pumpAndSettle();
    expect(split(), lessThan(mid));
    expect(find.text('−64.6'), findsOneWidget);
    expect(tester.widget<Text>(find.text('−64.6')).style!.color, Ink.soft);

    // Tied: the lead goes. Only the two scores are left.
    await tester.pumpWidget(bar(0, 0));
    await tester.pumpAndSettle();
    expect(find.byType(CountText), findsNWidgets(2));
    expect(find.textContaining('−'), findsNothing);
  });

  testWidgets('the guess grows from its caret, and the caret slides', (
    tester,
  ) async {
    final shown = AnimationController(vsync: tester);
    addTearDown(shown.dispose);
    Widget card(double caret) =>
        wide(GuessCard(sampleLeague(), caret: caret, shown: shown));
    await tester.pumpWidget(card(40));
    double scale() => tester
        .widget<Transform>(
          find.descendant(
            of: find.byType(GuessCard),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .storage[0];
    double caretAt() => tester
        .getCenter(
          find.descendant(
            of: find.byType(GuessCard),
            matching: find.byType(CustomPaint),
          ),
        )
        .dx;
    // Never from nothing: it starts at almost its full size.
    expect(scale(), Motion.small);
    shown.value = 0.5;
    await tester.pump();
    expect(scale(), inExclusiveRange(Motion.small, 1));
    // The pivot is the caret's tip: the tip does not move as the card grows.
    final tip = caretAt();
    shown.value = 1;
    await tester.pump();
    expect(scale(), 1);
    expect(caretAt(), closeTo(tip, 0.01));
    expect(
      tip - tester.getTopLeft(find.byType(GuessCard)).dx,
      closeTo(40, 0.01),
    );

    // The other score: the caret is between the two on the way.
    await tester.pumpWidget(card(318));
    await tester.pump(half);
    expect(caretAt(), inExclusiveRange(tip, tip + 278));
    await tester.pumpAndSettle();
    expect(caretAt(), closeTo(tip + 278, 0.01));
  });

  testWidgets('a banner grows into a list and makes its room', (tester) async {
    Widget list(Widget? banner) => wide(
      SizedBox(
        height: 200,
        child: Column(
          children: [
            Appear(child: banner),
            const SizedBox(key: ValueKey('next'), height: 10),
          ],
        ),
      ),
    );
    const banner = ActionBanner(
      key: ValueKey('best'),
      id: 'test.best',
      text: 'Chicago in for Miami',
      action: 'Use it',
      onTap: _none,
    );
    double next() => tester.getTopLeft(find.byKey(const ValueKey('next'))).dy;
    await tester.pumpWidget(list(null));
    final top = next();
    await tester.pumpWidget(list(banner));
    await tester.pump(half);
    // The part under it is on its way down.
    expect(next(), inExclusiveRange(top, top + 52));
    await tester.pumpAndSettle();
    expect(next(), top + 52);
    // It leaves the way it came.
    await tester.pumpWidget(list(null));
    await tester.pump(half);
    expect(next(), inExclusiveRange(top, top + 52));
    await tester.pumpAndSettle();
    expect(next(), top);
    expect(find.byType(ActionBanner), findsNothing);
  });

  testWidgets('a row slides to its new place in a list', (tester) async {
    Widget list(List<String> names) => wide(
      SizedBox(
        height: 200,
        child: Column(
          children: [
            for (final name in names)
              Moves(
                key: ValueKey(name),
                child: SizedBox(height: 40, child: Text(name)),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(list(['Buffalo', 'Denver', 'Miami']));
    await tester.pump();
    double at(String name) => tester.getTopLeft(find.text(name)).dy;
    final first = at('Buffalo'), last = at('Miami');
    await tester.pumpWidget(list(['Miami', 'Denver', 'Buffalo']));
    // The frame of the change shows every row where it was.
    await tester.pump();
    expect(at('Buffalo'), closeTo(first, 0.01));
    expect(at('Miami'), closeTo(last, 0.01));
    await tester.pump(half);
    expect(at('Buffalo'), inExclusiveRange(first, last));
    expect(at('Miami'), inExclusiveRange(first, last));
    expect(at('Denver'), first + 40);
    await tester.pumpAndSettle();
    expect(at('Buffalo'), last);
    expect(at('Miami'), first);
  });

  group('haptics', () {
    late List<String?> felt;

    void listen(WidgetTester tester) {
      felt = [];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            felt.add((call.arguments as String?)?.split('.').last);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    testWidgets('every kind of tap has its word', (tester) async {
      listen(tester);
      var taps = 0;
      await tester.pumpWidget(
        wide(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PillButton('Free cities', id: 'test.free', onTap: () => taps++),
              PillButton(
                'Swap',
                id: 'test.swap',
                haptic: Haptic.confirm,
                onTap: () => taps++,
              ),
              const PillButton('Pick a city', id: 'test.pick', onTap: null),
              Tap(
                id: 'test.silent',
                onTap: () => taps++,
                haptic: Haptic.none,
                child: const Text('row'),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Free cities'));
      expect(felt, ['selectionClick']);
      await tester.tap(find.text('Swap'));
      expect(felt, ['selectionClick', 'mediumImpact']);
      // A button that is off says nothing. A tap that another owner speaks
      // for says nothing here.
      await tester.tap(find.text('Pick a city'));
      await tester.tap(find.text('row'));
      expect(felt, hasLength(2));
      expect(taps, 3);
      await tester.pumpAndSettle();
    });

    testWidgets('a button gets a little smaller under a finger', (
      tester,
    ) async {
      listen(tester);
      await tester.pumpWidget(
        wide(const PillButton('Use it', id: 'test.use', onTap: _none)),
      );
      double scale() =>
          tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
      final shown = find.descendant(
        of: find.byType(AnimatedScale),
        matching: find.byType(Transform),
      );
      expect(scale(), 1);
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Use it')),
      );
      await tester.pump();
      expect(scale(), Motion.pressed);
      // On its way: no jump.
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.widget<Transform>(shown).transform.storage[0],
        inExclusiveRange(Motion.pressed, 1),
      );
      await finger.up();
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(felt, ['selectionClick']);
    });
  });
}
