import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/onboarding.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

void _none() {}

// A page part with a state of its own: the same state is the same page.
class _Kept extends StatefulWidget {
  const _Kept();

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The move between the pages of the way in, and the three pages that
/// show a live model: the welcome, the rules and the character.
void main() {
  setUpAll(loadFonts);

  final events = <(String, Map<String, Object>)>[];
  final sent = <Map<String, Object>>[];
  setUp(() {
    events.clear();
    sent.clear();
    Telemetry.sink = (name, properties) => events.add((name, properties));
  });
  tearDown(() => Telemetry.sink = null);

  group('the move between two pages', () {
    Widget page(int at, {bool kept = false}) => StepPage(
      padding: EdgeInsets.zero,
      step: at + 1,
      onBack: _none,
      action: PillButton('Action $at', id: 'gallery.example', onTap: _none),
      children: [
        Headline(['Page $at']),
        if (kept) const _Kept(),
      ],
    );

    Future<void> show(WidgetTester tester, int at, {bool reduced = false}) =>
        tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(390, 844),
                disableAnimations: reduced,
              ),
              child: StepFlow(
                page: at,
                order: at,
                child: page(at, kept: at == 0),
              ),
            ),
          ),
        );

    testWidgets('only what the page says moves; the action stays', (
      tester,
    ) async {
      usePhone(tester);
      await show(tester, 0);
      await tester.pumpAndSettle();
      final action = tester.getRect(find.byType(PillButton));
      final said = tester.getTopLeft(find.text('PAGE 0'));
      await show(tester, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // Both pages are there. The old one goes left, the new one comes
      // from the right, and the one action has not moved.
      expect(tester.getTopLeft(find.text('PAGE 0')).dx, lessThan(said.dx));
      expect(tester.getTopLeft(find.text('PAGE 1')).dx, greaterThan(said.dx));
      expect(tester.getTopLeft(find.text('PAGE 1')).dy, said.dy);
      expect(tester.getRect(find.byType(PillButton).last), action);
      // The old page takes no tap on its way out.
      expect(find.text('Action 0').hitTestable(), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('PAGE 0'), findsNothing);
      expect(find.text('Action 0'), findsNothing);
      expect(tester.getTopLeft(find.text('PAGE 1')).dx, closeTo(said.dx, 0.1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a change back in the middle brings the same page back', (
      tester,
    ) async {
      usePhone(tester);
      await show(tester, 0);
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(_Kept));
      final said = tester.getTopLeft(find.text('PAGE 0'));
      await show(tester, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final away = tester.getTopLeft(find.text('PAGE 0')).dx;
      expect(away, lessThan(said.dx));
      await show(tester, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      // It turns round from where it is: no jump to an end.
      expect(
        tester.getTopLeft(find.text('PAGE 0')).dx,
        inExclusiveRange(away - 12, said.dx),
      );
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(_Kept)), same(state));
      expect(find.text('PAGE 1'), findsNothing);
      expect(tester.getTopLeft(find.text('PAGE 0')).dx, closeTo(said.dx, 0.1));
      expect(find.text('Action 0').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reduce Motion: the page fades, nothing slides', (
      tester,
    ) async {
      usePhone(tester);
      await show(tester, 0, reduced: true);
      await tester.pumpAndSettle();
      final said = tester.getTopLeft(find.text('PAGE 0'));
      await show(tester, 1, reduced: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopLeft(find.text('PAGE 0')), said);
      expect(tester.getTopLeft(find.text('PAGE 1')).dx, said.dx);
      await tester.pumpAndSettle();
      expect(find.text('PAGE 0'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the ticks fill from what the page before showed', (
      tester,
    ) async {
      usePhone(tester);
      await show(tester, 0);
      await tester.pumpAndSettle();
      await show(tester, 1);
      await tester.pump();
      final ticks = tester.widget<StepTicks>(find.byType(StepTicks).last);
      expect((ticks.from, ticks.done), (1, 2));
      await tester.pumpAndSettle();
    });
  });

  group('the first pages', () {
    late FakeSource source;
    final edges = <double?>[];
    final weathers = <IntroWeather?>[];

    Future<Session> open(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      bool cast = true,
    }) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      edges.clear();
      weathers.clear();
      source = FakeSource();
      final session = Session(
        source: source,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      addTearDown(session.dispose);
      final globe = GlobeCast((payload) async => sent.add(payload));
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view),
            child: ListenableBuilder(
              listenable: session,
              builder: (context, _) => OnboardingPage(
                session: session,
                cast: cast ? globe : null,
                globe: GlobeStage(edge: edges.add, weather: weathers.add),
              ),
            ),
          ),
        ),
      );
      await session.begin();
      await tester.pumpAndSettle();
      return session;
    }

    List<Map<String, Object>> calls(String action, [String? slot]) => [
      for (final call in sent)
        if (call['action'] == action && (slot == null || call['slot'] == slot))
          call,
    ];

    // The page changes, and the timers of its live parts run out.
    Future<void> settle(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    testWidgets('the welcome: the mascot on the globe, in each weather', (
      tester,
    ) async {
      final loops = Motion.loops;
      Motion.loops = true;
      addTearDown(() => Motion.loops = loops);
      await open(tester);
      // No weather marks over the character any more.
      expect(find.byType(SlotTag), findsNothing);
      expect(edges.last, GlobeStage.top);
      final placed = calls('place', 'hero').single;
      expect(placed['model'], 'mascot');
      expect(placed['cue'], Cues.enter);
      expect(weathers.whereType<IntroWeather>(), isEmpty);
      // After its entrance it plays one weather after the other, and the
      // globe's map shows each.
      await tester.pump(Motion.castEnter);
      await tester.pump();
      expect(weathers.last, IntroWeather.snow);
      expect(calls('play', 'hero').last['cue'], Cues.weatherSnow);
      await tester.pump(Motion.castPlay);
      expect(calls('play', 'hero').last['cue'], Cues.breath);
      await tester.pump(Motion.castRest);
      await tester.pump();
      expect(weathers.last, IntroWeather.rain);
      expect(calls('play', 'hero').last['cue'], Cues.weatherRain);
      // On: the mascot leaves with its page, and the map is as it was.
      await tester.tap(find.text('Start a league'));
      await tester.pump();
      expect(calls('clear', 'hero'), isNotEmpty);
      expect(weathers.last, isNull);
      await settle(tester);
      expect(find.text('Start a league'), findsNothing);
      expect(edges.last, greaterThan(GlobeStage.top));
      expect(edges.last, lessThan(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the welcome with Reduce Motion: the mascot holds still', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await open(tester);
      await tester.pump(Motion.castEnter + Motion.castPlay);
      expect(calls('place', 'hero'), hasLength(1));
      expect(calls('play'), isEmpty);
      expect(weathers.whereType<IntroWeather>(), isEmpty);
    });

    for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
      testWidgets('the rules at ${size.width.round()}: each rate on one line', (
        tester,
      ) async {
        final session = await open(tester, size: size);
        session.want(Goal.start);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('WEATHER'), findsOneWidget);
        for (final amount in const ['0.2 in', '0.1 in', '0.5°F']) {
          final line = find.ancestor(
            of: find.text(amount),
            matching: find.byType(Row),
          );
          final row = tester.getRect(line.first);
          expect(
            find.descendant(of: line.first, matching: find.text('1 point')),
            findsOneWidget,
          );
          // One line of type, inside the screen.
          expect(row.height, lessThanOrEqualTo(Txt.rule.fontSize! * 1.3));
          expect(row.right, lessThanOrEqualTo(size.width));
        }
        expect(
          find.text('7 of your 8 cities score each week.', findRichText: true),
          findsOneWidget,
        );
        expect(find.byType(CityTray), findsOneWidget);
        // The three gauges are the live models, each in its own place.
        final gauges = {
          for (final call in calls('place'))
            if ('${call['slot']}'.startsWith('gauge-')) call['slot']: call,
        };
        expect(gauges.keys, {'gauge-snow', 'gauge-rain', 'gauge-temperature'});
        expect(gauges['gauge-snow']!['model'], 'snowGauge');
        // Each fills by a point, one after the other.
        expect(calls('play', 'gauge-snow').last['cue'], 'fillPulseSnow');
        expect(calls('play', 'gauge-rain').last['cue'], 'fillPulseRain');
        expect(calls('play', 'gauge-temperature').last['cue'], 'fillPulseHeat');
      });
    }

    testWidgets('a tap on a gauge fills it again, and leaves a record', (
      tester,
    ) async {
      final session = await open(tester);
      session.want(Goal.start);
      await settle(tester);
      final before = calls('play', 'gauge-rain').length;
      events.clear();
      await tester.tap(find.text('0.1 in'));
      await tester.pump();
      expect(calls('play', 'gauge-rain'), hasLength(before + 1));
      final tap = events.singleWhere((event) => event.$1 == 'client.ui.tapped');
      expect(tap.$2['control'], 'rules.gauge');
      expect(tap.$2['metric'], 'rain');
      // Back: the gauges leave with their page.
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pump();
      expect(calls('clear', 'gauge-rain'), isNotEmpty);
      await settle(tester);
      expect(find.text('Start a league'), findsOneWidget);
      expect(edges.last, closeTo(GlobeStage.top, 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the rules with no globe: the pictures of the gauges', (
      tester,
    ) async {
      final session = await open(tester, cast: false);
      session.want(Goal.start);
      await settle(tester);
      expect(sent, isEmpty);
      expect(
        find.descendant(
          of: find.byType(RuleLine),
          matching: find.byType(CastArt),
        ),
        findsNWidgets(3),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a character lives in its circle, and plays when chosen', (
      tester,
    ) async {
      final session = await open(tester);
      session.want(Goal.start);
      await settle(tester);
      await session.google();
      await settle(tester);
      expect(session.stage, Stage.you);
      // The globe is out of sight: space is behind the circle's window.
      expect(edges.last, closeTo(GlobeStage.away, 0.01));
      final first = calls('place', 'avatar').last;
      expect(first['model'], session.character.name);
      // It came with no take: nobody chose it yet.
      expect(first.containsKey('cue'), isFalse);
      // In the circle, not over the screen: no higher than the circle.
      final circle = tester.getRect(find.byType(LiveAvatar));
      expect(circle.size, const Size.square(Sizes.mascotSmall));
      expect(first['height'], lessThan(Sizes.mascotSmall));
      events.clear();
      session.choose(CastModel.penguinAvatar);
      await tester.pump();
      await tester.pump();
      final chosen = calls('place', 'avatar').last;
      expect(chosen['model'], 'penguinAvatar');
      expect(chosen['cue'], 'pickedPenguin');
      // No moment takes the screen.
      expect(events.where((event) => event.$2['staged'] == true), isEmpty);
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
