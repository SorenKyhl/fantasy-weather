// The big moments of the person's own: what the cast is asked to play,
// when the page gives up the screen, and what the record and the phone's
// motor say.
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/moments.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  final events = <(String, Map<String, Object>)>[];
  final sent = <Map<String, Object>>[];
  final haptics = <String>[];
  late GlobeCast cast;
  late MomentDirector director;

  setUp(() {
    events.clear();
    sent.clear();
    haptics.clear();
    Telemetry.sink = (name, properties) => events.add((name, properties));
    cast = GlobeCast((payload) async => sent.add(payload));
    director = MomentDirector(cues: true)..cast = cast;
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        });
  });
  tearDown(() {
    Takes.reset();
    Telemetry.sink = null;
    director.dispose();
  });

  List<String> names() => [for (final event in events) event.$1];
  Map<String, Object> last(String name) =>
      events.lastWhere((event) => event.$1 == name).$2;

  CastHit hit(String cue, {String slot = 'hero', bool reduced = false}) =>
      CastHit.tryParse({
        'slot': slot,
        'cue': cue,
        'index': 0,
        'tick': 252,
        'hit': 0.42,
        'seconds': 0.8,
        'reduced': reduced,
      })!;

  testWidgets('a pick: the toy drops at once, the mascot answers after', (
    tester,
  ) async {
    director.play(Moment.pick('Buffalo', 'great'));
    expect(director.now!.lines, ['Buffalo']);
    await tester.pump(Duration.zero);
    // The toy first, with its puff of snow.
    expect(sent.single['slot'], 'toy');
    expect(sent.single['cue'], 'drop');
    expect(sent.single['prop'], 'snowPuff');
    expect(sent.single['propCue'], 'puffBurst');
    expect(sent.single['plane'], 'card');
    await tester.pump(Cues.answerAfter('great'));
    expect(sent.last['slot'], 'hero');
    expect(sent.last['cue'], 'pickGreat');
    // The record says what the game asked for and why. What played is
    // the globe's own record (client.globe.cast).
    expect(last('client.moment.started'), {
      'moment': 'pick',
      'cue': 'pickGreat',
      'staged': true,
      'city': 'Buffalo',
      'strength': 'great',
    });
    // It ends by itself, and the actors leave.
    await tester.pump(Cues.pickFor('great'));
    expect(director.now, isNull);
    expect([
      for (final call in sent.where((c) => c['action'] == 'clear'))
        call['slot'],
    ], containsAll(['hero', 'toy']));
    expect(last('client.moment.finished')['how'], 'ended');
    expect(last('client.moment.finished')['shown'], true);
  });

  test('how long a pick may hold the screen', () {
    // A person who picks fast must not wait: under a second, and only a
    // great pick, the reward, may run longer. The turn is the shortest.
    expect(Cues.pickFor('small'), lessThan(const Duration(seconds: 1)));
    expect(Cues.pickFor('good'), lessThan(const Duration(seconds: 1)));
    expect(Cues.pickFor('great'), lessThan(const Duration(milliseconds: 1500)));
    expect(Cues.turnFor, lessThan(const Duration(milliseconds: 500)));
    expect(Cues.pick('small'), 'pickSmall');
    expect(Cues.pick('good'), 'pickGood');
    expect(Cues.arrive('bearAvatar'), 'arriveBear');
    expect(Cues.picked('penguinAvatar'), 'pickedPenguin');
  });

  testWidgets('the haptic comes from the contact, heavier for the stamp', (
    tester,
  ) async {
    director.play(Moment.leagueCreated('Porch'));
    await tester.pump(Duration.zero);
    expect(sent.single['cue'], 'stamp');
    expect(sent.single['prop'], 'stamp');
    // Nothing from a timer: the motor waits for the frame of the contact.
    await tester.pump(const Duration(milliseconds: 600));
    expect(haptics, isEmpty);
    cast.onHit!(hit('stamp'));
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
    expect(last('client.moment.hit')['cue'], 'stamp');
    expect(last('client.moment.hit')['moment'], 'league_created');
    // Under Reduce Motion the take is a still: its contact is quiet.
    haptics.clear();
    cast.onHit!(hit('stamp', reduced: true));
    expect(haptics, isEmpty);
    expect(last('client.moment.hit')['reduced'], true);
    await tester.pump(Cues.stampFor);
  });

  testWidgets('a contact that comes late is quiet, and in the record', (
    tester,
  ) async {
    void quiet(String why, {String? after}) {
      expect(haptics, isEmpty, reason: why);
      final record = last('client.moment.hit');
      expect(record['matched'], false, reason: why);
      expect(record.containsKey('moment'), false, reason: why);
      expect(record['after'], after, reason: why);
      expect(record.containsKey('after_ms'), after != null, reason: why);
    }

    // Before any moment: nothing plays.
    cast.onHit!(hit('pickSmall'));
    quiet('no moment yet');

    // After the moment ended by its clock.
    director.play(Moment.pick('Buffalo', 'small'));
    await tester.pump(Cues.answerAfter('small'));
    cast.onHit!(hit('pickSmall'));
    expect(haptics, hasLength(1));
    expect(last('client.moment.hit')['matched'], true);
    expect(last('client.moment.hit')['moment'], 'pick');
    await tester.pump(Cues.pickFor('small'));
    expect(director.now, isNull);
    expect(last('client.moment.finished')['hits'], 1);
    haptics.clear();
    cast.onHit!(hit('pickSmall'));
    quiet('after the end', after: 'pick');

    // After a touch skipped it.
    director.play(Moment.leagueCreated('Porch'));
    await tester.pump(Duration.zero);
    director.skip();
    cast.onHit!(hit('stamp'));
    quiet('after a skip', after: 'league_created');

    // Another slot, and another take in the same slot, while one plays.
    director.play(Moment.yourTurn());
    await tester.pump(Duration.zero);
    cast.onHit!(hit(Cues.yourTurn, slot: 'toy'));
    quiet('another slot', after: 'league_created');
    cast.onHit!(hit('stamp'));
    quiet('the take before', after: 'league_created');
    // The late ones are not in the moment's count.
    cast.onHit!(hit(Cues.yourTurn));
    expect(haptics, hasLength(1));
    await tester.pump(Cues.turnFor);
    expect(last('client.moment.finished')['hits'], 1);

    // A new moment took the place of one: the old take's contact is late.
    haptics.clear();
    director.play(Moment.leagueCreated('Porch'));
    director.play(Moment.yourTurn());
    await tester.pump(Duration.zero);
    cast.onHit!(hit('stamp'));
    quiet('replaced', after: 'league_created');
    director.skip();
  });

  testWidgets('a take in place has its haptic while its part is there', (
    tester,
  ) async {
    usePhone(tester);
    // The end of the draft: no staged moment, the page's own mascot and
    // its line of toys.
    await tester.pumpWidget(
      inApp(
        Column(
          children: [
            LiveMascot(cast: cast, cue: Cues.cheerBig),
            LiveToy('Buffalo', cast: cast, cue: Cues.lineUp),
          ],
        ),
      ),
    );
    await tester.pump(Duration.zero);
    expect(director.now, isNull);
    cast.onHit!(hit(Cues.cheerBig));
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
    expect(last('client.moment.hit'), containsPair('matched', true));
    expect(last('client.moment.hit')['moment'], Cues.cheerBig);
    cast.onHit!(hit(Cues.lineUp, slot: 'toy-buffalo'));
    expect(haptics, hasLength(2));
    // Not its take, and not its slot.
    cast.onHit!(hit('stamp'));
    cast.onHit!(hit(Cues.lineUp, slot: 'toy-seattle'));
    expect(haptics, hasLength(2));
    expect(last('client.moment.hit')['matched'], false);
    // The page left, and its slots were cleared: a contact after is late.
    await tester.pumpWidget(inApp(const SizedBox()));
    expect(sent.where((call) => call['action'] == 'clear'), hasLength(2));
    haptics.clear();
    cast.onHit!(hit(Cues.cheerBig));
    cast.onHit!(hit(Cues.lineUp, slot: 'toy-buffalo'));
    expect(haptics, isEmpty);
    expect(last('client.moment.hit')['matched'], false);
  });

  test('no stage where the globe cannot show it well', () {
    for (final (why, set) in <(String, void Function(MomentDirector))>[
      ('globe_not_ready', (d) => d.cast = null),
      ('globe_recovering', (d) => d.recovering = true),
      ('reduce_motion', (d) => d.reduced = true),
    ]) {
      final held = MomentDirector(cues: true)..cast = cast;
      set(held);
      sent.clear();
      held.play(Moment.yourTurn());
      expect(held.now, isNull, reason: why);
      expect(sent, isEmpty, reason: why);
      expect(last('client.moment.finished'), {
        'moment': 'your_turn',
        'shown': false,
        'why': why,
      });
      held.dispose();
    }
    // A renderer that cannot play an authored take (iOS and Android can).
    final other = MomentDirector(cues: false)..cast = cast;
    other.play(Moment.yourTurn());
    expect(other.now, isNull);
    expect(last('client.moment.finished')['why'], 'no_cues');
    other.dispose();
  });

  testWidgets('a touch ends the moment at once, and still counts', (
    tester,
  ) async {
    usePhone(tester);
    var taps = 0;
    final scroll = ScrollController(initialScrollOffset: 120);
    addTearDown(scroll.dispose);
    Widget app() => inApp(
      ListenableBuilder(
        listenable: director,
        builder: (context, _) => MomentStage(
          lines: director.now?.lines,
          top: director.now?.top ?? Cues.centreTop,
          onSkip: director.skip,
          child: ListView(
            controller: scroll,
            children: [
              const _Counts(),
              const SizedBox(height: 400),
              PillButton('Pick', id: 'draft.pick', onTap: () => taps++),
              const SizedBox(height: 1200),
            ],
          ),
        ),
      ),
    );
    _Counts.made = 0;
    await tester.pumpWidget(app());
    final at = tester.getCenter(find.text('Pick'));
    director.play(Moment.pick('Buffalo', 'small'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // The page is gone from sight and its headline stands.
    expect(find.text('BUFFALO'), findsOneWidget);
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      0,
    );
    // It kept its place.
    expect(scroll.offset, 120);
    events.clear();
    await tester.tapAt(at);
    await tester.pump();
    // The moment is over at once, and the tap pressed the button under it.
    expect(director.now, isNull);
    expect(taps, 1);
    expect(find.text('BUFFALO'), findsNothing);
    expect(names(), [
      'client.ui.touched',
      'client.moment.finished',
      'client.ui.tapped',
    ]);
    expect(last('client.moment.finished')['how'], 'skipped');
    expect(scroll.offset, 120);
    // The page under the stage was built one time: it kept its state.
    expect(_Counts.made, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('a friend arrives in the lobby: their character, short', (
    tester,
  ) async {
    director.play(Moment.friend('Squall Line', 'bearAvatar'));
    expect(director.now!.lines, ['Squall Line', 'is in.']);
    await tester.pump(Duration.zero);
    expect(sent.single['model'], 'bearAvatar');
    expect(sent.single['cue'], 'arriveBear');
    await tester.pump(Cues.shortFor);
    expect(director.now, isNull);
  });

  testWidgets('two lineup changes close together: only the last plays again', (
    tester,
  ) async {
    await tester.runAsync(() async {
      director.lineup(Moment.lineup('Denver', 'Seattle'));
      expect(director.now!.name, 'lineup_changed');
      director.skip();
      // Two more, at once: neither plays now, and the last one waits.
      director
        ..lineup(Moment.lineup('Seattle', 'Denver'))
        ..lineup(Moment.lineup('Buffalo', 'Denver'));
      expect(director.now, isNull);
      await Future<void>.delayed(
        Cues.lineupApart + const Duration(milliseconds: 100),
      );
      expect(director.now!.name, 'lineup_changed');
      expect(
        events.where((e) => e.$1 == 'client.moment.started').last.$2['city'],
        'Buffalo',
      );
      expect(
        events.where((e) => e.$1 == 'client.moment.started'),
        hasLength(2),
      );
      director.skip();
    });
  });

  testWidgets('the globe faces home before a moment of the way in', (
    tester,
  ) async {
    var faced = 0;
    director.onStage = () => faced++;
    director.play(Moment.yourTurn());
    expect(faced, 1);
    await tester.pump(Cues.turnFor);
  });

  testWidgets('the actors fit a narrow phone, a common one and a wide one', (
    tester,
  ) async {
    for (final width in [320.0, 390.0, 440.0]) {
      sent.clear();
      director
        ..width = width
        ..play(Moment.pick('Buffalo', 'great'));
      await tester.pump(Cues.answerAfter('great'));
      final toy = sent.firstWhere((call) => call['slot'] == 'toy');
      final hero = sent.firstWhere((call) => call['slot'] == 'hero');
      // The cast's own fit: the mascot at most 32% of the width, the toy
      // at most 26%, and never more than on a common phone.
      expect(
        hero['height'],
        width == 320
            ? 102
            : width == 390
            ? 124
            : 140,
      );
      expect(
        toy['height'],
        width == 320
            ? 83
            : width == 390
            ? 101
            : 114,
      );
      expect(hero['x'], 0.31);
      expect(toy['x'], 0.76);
      director.skip();
      // The line of eight toys, and its quiet pictures, stay on the
      // screen with room at both edges.
      expect(Cues.linePitch(width) * 8, lessThanOrEqualTo(width - 16));
      expect(Space.s36 * 8, lessThan(width));
    }
    expect(Cues.linePitch(320), 38);
    expect(Cues.linePitch(390), Sizes.lineToy);
    expect(Cues.centre(320).height, 132);
    expect(Cues.centre(390).height, 164);
  });

  testWidgets('the headline ends over the stamp at the top of its lift', (
    tester,
  ) async {
    // The last one is a common Android phone: a short status bar and a
    // 48 dp bar of three buttons at the foot.
    for (final (size, bar, foot) in const [
      (Size(390, 844), 47.0, 34.0),
      (Size(375, 667), 47.0, 34.0),
      (Size(320, 568), 47.0, 34.0),
      (Size(360, 800), 24.0, 48.0),
    ]) {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      tester.view.padding = FakeViewPadding(top: bar * 2, bottom: foot * 2);
      addTearDown(tester.view.reset);
      // Every actor stands over the bar at the foot, with its whole reach
      // on the screen.
      for (final stand in [Cues.centre, Cues.answer, Cues.toy, Cues.bench]) {
        expect(
          stand(size.width).y * size.height,
          lessThan(size.height - foot - Space.s24),
          reason: '$size',
        );
      }
      for (final top in [Cues.stampTop, Cues.dropTop, Cues.centreTop]) {
        expect(top(size), greaterThan(bar), reason: '$size');
      }
      for (final moment in [
        Moment.leagueCreated('Peaks'),
        Moment.leagueCreated('The Very Long League Name'),
        Moment.pick('Salt Lake City', 'great'),
        Moment.friend('Squall Line', 'bearAvatar')!,
      ]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData.fromView(tester.view),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: MomentStage(
                lines: moment.lines,
                top: moment.top,
                onSkip: () {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        final title = tester.getRect(find.byType(Headline));
        final why = '${moment.name} at $size';
        // Clear of the actors' reach, with its gap, and of the status bar.
        expect(
          title.bottom,
          lessThanOrEqualTo(moment.top(size) - Cues.headGap + 0.01),
          reason: why,
        );
        expect(title.top, greaterThanOrEqualTo(bar), reason: why);
        expect(title.left, greaterThanOrEqualTo(0), reason: why);
        expect(title.right, lessThanOrEqualTo(size.width), reason: why);
        expect(tester.takeException(), isNull, reason: why);
      }
    }
    // The stamp's own numbers at 390 x 844: its top is at 241.
    expect(Cues.stampTop(const Size(390, 844)), closeTo(241.2, 0.1));
  });

  testWidgets('a picked toy goes on with its own idle when it has landed', (
    tester,
  ) async {
    director.catalog = {'idleBuffalo', 'idleWobble', 'drop'};
    director.play(Moment.pick('Buffalo', 'great'));
    await tester.pump(Cues.dropFor);
    final idle = sent.lastWhere((call) => call['action'] == 'play');
    expect(idle['slot'], 'toy');
    expect(idle['cue'], 'idleBuffalo');
    director.skip();
    // A city with no signature take has the idle that every toy has.
    expect(Cues.idle('cityTulsa', director.catalog), 'idleWobble');
    expect(Cues.idle('cityTulsa', const {}), isNull);
    // After a skip nothing more is asked of the cast for that moment.
    sent.clear();
    director.play(Moment.pick('Buffalo', 'small'));
    director.skip();
    sent.clear();
    await tester.pump(Cues.dropFor);
    expect(sent, isEmpty);
  });

  testWidgets('a new moment takes the place of the one that plays', (
    tester,
  ) async {
    director.play(Moment.yourTurn());
    director.play(Moment.pick('Seattle', 'good'));
    expect(director.now!.name, 'pick');
    expect(
      events.where((e) => e.$1 == 'client.moment.finished').single.$2['how'],
      'replaced',
    );
    await tester.pump(Cues.pickFor('good'));
    expect(director.now, isNull);
  });
}

/// Counts how many times its state was made: one time for a page that
/// keeps its state.
class _Counts extends StatefulWidget {
  const _Counts();
  static int made = 0;

  @override
  State<_Counts> createState() => _CountsState();
}

class _CountsState extends State<_Counts> {
  @override
  void initState() {
    super.initState();
    _Counts.made++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
