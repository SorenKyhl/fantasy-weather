// Every tap and action leaves a record. These tests press every control of
// every page and of every gallery entry, and walk the actions that are not
// a tap. The stamp that the tracker adds to each event (screen, league,
// week, seq, the phone) is tested in session_test.dart.
import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/gallery.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:fantasy_weather/game/onboarding.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

typedef Event = (String name, Map<String, Object> properties);

void main() {
  setUpAll(loadFonts);

  final events = <Event>[];
  setUp(() {
    events.clear();
    Telemetry.sink = (name, properties) => events.add((name, properties));
  });
  tearDown(() => Telemetry.sink = null);

  List<String> names() => [for (final event in events) event.$1];
  List<Map<String, Object>> of(String name) => [
    for (final event in events)
      if (event.$1 == name) event.$2,
  ];

  // The controls that a finger can press now.
  List<Element> enabled(WidgetTester tester) => [
    for (final element in find.byType(Tap, skipOffstage: false).evaluate())
      if ((element.widget as Tap).onTap != null) element,
  ];

  /// Presses each enabled control of a page, each on a page that was built
  /// anew, and expects one `client.ui.tapped` with a control id for each.
  /// Gives the ids that it pressed.
  Future<Set<String>> pressAll(
    WidgetTester tester,
    Future<void> Function() build,
  ) async {
    await build();
    final count = enabled(tester).length;
    final pressed = <String>{};
    for (var i = 0; i < count; i++) {
      await build();
      final controls = enabled(tester);
      if (i >= controls.length) break;
      final tap = controls[i].widget as Tap;
      // A review tool that runs a measurement for many seconds. It goes
      // through the same door: the rule tests see its id.
      if (tap.id.startsWith('settings.measure_')) continue;
      events.clear();
      // The detector that Tap builds: its one child.
      GestureDetector? detector;
      controls[i].visitChildElements(
        (child) => detector = child.widget as GestureDetector,
      );
      detector!.onTap!();
      await tester.pump();
      final tapped = of('client.ui.tapped');
      expect(tapped, hasLength(1), reason: 'control ${tap.id}');
      final control = tapped.single['control']! as String;
      expect(control, tap.id);
      expect(Telemetry.shape.hasMatch(control), isTrue, reason: control);
      pressed.add(control);
      await tester.pumpAndSettle();
    }
    return pressed;
  }

  group('every tap makes one event', () {
    for (final entry in galleryEntries) {
      testWidgets('gallery: ${entry.component}, ${entry.state}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(780, 1200);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final league = sampleLeague();
        await pressAll(tester, () async {
          await tester.pumpWidget(
            KeyedSubtree(
              key: UniqueKey(),
              child: inApp(
                SingleChildScrollView(
                  child: SizedBox(width: 358, child: entry.build(league)),
                ),
              ),
            ),
          );
          await tester.pump();
        });
      });
    }

    // Each page of the game, and the state it needs.
    final pages = <String, void Function(GameController game)>{
      'This week': (game) {},
      'This week, the app’s guess': (game) => game.showGuess(true),
      'This week, the week menu': (game) => game.setWeekMenu(true),
      'This week, a pair': (game) => game.openDuel(0),
      'This week, a city card': (game) => game.openCity('Buffalo'),
      'My cities': (game) => game.show(GameTab.cities),
      'Free cities': (game) => game
        ..show(GameTab.cities)
        ..open(GamePage.free),
      'All cities': (game) => game
        ..show(GameTab.cities)
        ..open(GamePage.all),
      'The swap sheet': (game) => game
        ..show(GameTab.cities)
        ..open(GamePage.free)
        ..startSwap(game.free.first.name),
      'League': (game) => game.show(GameTab.league),
      'The result': (game) => game
        ..show(GameTab.league)
        ..open(GamePage.result),
      'How scoring works': (game) => game
        ..show(GameTab.league)
        ..open(GamePage.scoring),
      'Settings': (game) => game
        ..show(GameTab.league)
        ..open(GamePage.settings),
      'Pick your 8': (game) => game.open(GamePage.draft),
    };
    final all = <String>{};
    for (final page in pages.entries) {
      testWidgets('page: ${page.key}', (tester) async {
        usePhone(tester);
        final pressed = await pressAll(tester, () async {
          final game = GameController(
            repository: sampleRepository(),
            globe: FakeGlobe(),
          );
          addTearDown(game.dispose);
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData.fromView(tester.view),
                child: ListenableBuilder(
                  listenable: game,
                  builder: (context, _) => GameShell(
                    key: ObjectKey(game),
                    game: game,
                    background: const SizedBox.expand(),
                    exits: [('Sign out', () {})],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          page.value(game);
          await tester.pumpAndSettle();
        });
        expect(pressed, isNotEmpty);
        all.addAll(pressed);
      });
    }

    test('the pages reach the controls of the game', () {
      // Proof that the sweep presses real controls, not an empty list.
      expect(
        all,
        containsAll([
          'tab.week',
          'tab.cities',
          'tab.league',
          'week.row',
          'week.score_mine',
          'week.week_chip',
          'week_menu.week',
          'duel.scores',
          'city.back',
          'city.slot_tag',
          'cities.city',
          'cities.free',
          'free.add',
          'swap.out',
          'swap.confirm',
          'swap.cancel',
          'swap.scrim',
          'league.settings',
          'result.share',
          'page.back',
          'settings.sign_out',
        ]),
      );
    });

    for (final stage in [
      Stage.welcome,
      Stage.stalled,
      Stage.rules,
      Stage.signIn,
      Stage.you,
      Stage.start,
      Stage.join,
    ]) {
      testWidgets('the way in: ${stage.name}', (tester) async {
        usePhone(tester);
        final pressed = await pressAll(tester, () async {
          final source = FakeSource();
          final session = Session(
            source: source,
            api: ApiClient(
              base: Uri.parse('http://api.test'),
              token: source.token,
              client: MockClient((_) async => http.Response('{}', 200)),
            ),
            pickPhoto: () async => null,
          )..stage = stage;
          addTearDown(session.dispose);
          await tester.pumpWidget(
            KeyedSubtree(
              key: UniqueKey(),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: MediaQuery(
                  data: MediaQueryData.fromView(tester.view),
                  child: ListenableBuilder(
                    listenable: session,
                    builder: (context, _) => OnboardingPage(session: session),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        });
        expect(pressed, isNotEmpty);
      });
    }
  });

  group('every tap makes one event, in a league that forms', () {
    // The lobby and the draft of a league of two, as the backend gives
    // them: the first screens of a new person's own league.
    Future<void> league(
      WidgetTester tester, {
      required String status,
      bool second = false,
      Future<void> Function()? then,
    }) async {
      usePhone(tester);
      final source = FakeSource()
        ..who = const Account(uid: 'anonymous-1', anonymous: false);
      source.docs['leagues/porch'] = {
        'name': 'Porch',
        'size': 2,
        'status': status,
        'invite_code': 'K7M2QX',
        'created_by_uid': 'anonymous-1',
        'season_start_date': '2027-01-04',
        'city_ids': ['buffalo', 'denver', 'miami', 'seattle'],
        'draft_picks': <Object>[],
        'current_week': 0,
      };
      source.docs['leagues/porch/teams/team-1'] = {
        'name': 'Mob',
        'seat': 0,
        'owner_uid': 'anonymous-1',
      };
      if (second) {
        source.docs['leagues/porch/teams/team-2'] = {'name': 'Line', 'seat': 1};
      }
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      final session = Session(
        source: source,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      addTearDown(session.dispose);
      await tester.pumpWidget(
        KeyedSubtree(
          key: UniqueKey(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData.fromView(tester.view),
              child: ListenableBuilder(
                listenable: session,
                builder: (context, _) =>
                    OnboardingPage(session: session, share: (_) {}),
              ),
            ),
          ),
        ),
      );
      await session.begin();
      await tester.pumpAndSettle();
      await then?.call();
    }

    testWidgets('the lobby, alone in the league', (tester) async {
      final pressed = await pressAll(
        tester,
        () => league(tester, status: 'forming'),
      );
      expect(
        pressed,
        containsAll(['invite.copy', 'invite.share', 'lobby.leave']),
      );
    });

    testWidgets('the lobby, with every seat taken', (tester) async {
      final pressed = await pressAll(
        tester,
        () => league(tester, status: 'forming', second: true),
      );
      expect(
        pressed,
        containsAll([
          'lobby.start_draft',
          'invite.copy',
          'invite.share',
          'lobby.leave',
        ]),
      );
    });

    testWidgets('the lobby, the delete question', (tester) async {
      final pressed = await pressAll(
        tester,
        () => league(
          tester,
          status: 'forming',
          then: () async {
            await tester.tap(find.text('Leave league'));
            await tester.pumpAndSettle();
          },
        ),
      );
      expect(pressed, containsAll(['lobby.delete', 'lobby.delete_cancel']));
    });

    testWidgets('the draft, my turn', (tester) async {
      final pressed = await pressAll(
        tester,
        () => league(tester, status: 'drafting', second: true),
      );
      expect(pressed, contains('draft.city'));
    });

    testWidgets('the draft, with a city chosen', (tester) async {
      final pressed = await pressAll(
        tester,
        () => league(
          tester,
          status: 'drafting',
          second: true,
          then: () async {
            await tester.tap(find.byType(PickRow).first);
            await tester.pumpAndSettle();
          },
        ),
      );
      expect(pressed, containsAll(['draft.city', 'draft.pick']));
    });
  });

  group('what is not a tap', () {
    late FakeGlobe globe;
    late GameController game;
    final did = <Event>[];

    Future<void> start(WidgetTester tester) async {
      usePhone(tester);
      globe = FakeGlobe();
      did.clear();
      game = GameController(repository: sampleRepository(), globe: globe)
        ..onEvent = (name, properties) => did.add((name, properties));
      addTearDown(game.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view),
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) =>
                  GameShell(game: game, background: const SizedBox.expand()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Map<String, Object> last(String name) =>
        did.lastWhere((event) => event.$1 == 'client.$name').$2;

    testWidgets('a pair: opened, stepped, closed, with who closed it', (
      tester,
    ) async {
      await start(tester);
      game.openDuel(0);
      await tester.pumpAndSettle();
      expect(last('duel.opened')['from'], 'row');
      expect(last('duel.opened')['city'], isA<String>());
      // A swipe of the caption: one drag, and the step it made.
      await tester.drag(
        find.byKey(const ValueKey('duel-caption')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      expect(last('duel.stepped')['step'], 1);
      expect(of('client.ui.dragged').single['control'], 'duel.caption');
      expect(of('client.ui.dragged').single['outcome'], 'next');
      // A pinch on the globe.
      globe.pinchOut();
      await tester.pumpAndSettle();
      expect(last('duel.closed')['by'], 'pinch');
      // A pull up of the caption.
      game.openDuel(0);
      await tester.pumpAndSettle();
      events.clear();
      await tester.drag(
        find.byKey(const ValueKey('duel-caption')),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(last('duel.closed')['by'], 'pull');
      expect(of('client.ui.dragged').single['outcome'], 'closed');
    });

    testWidgets('a city card: who closed it, and how long it was open', (
      tester,
    ) async {
      await start(tester);
      game.openCity('Buffalo', from: 'label');
      await tester.pumpAndSettle();
      expect(last('city.opened'), {'city': 'Buffalo', 'from': 'label'});
      // A drag that springs back is a drag, and closes nothing.
      await tester.dragFrom(const Offset(195, 440), const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(of('client.ui.dragged').single['outcome'], 'stayed');
      expect(did.where((event) => event.$1 == 'client.city.closed'), isEmpty);
      events.clear();
      await tester.flingFrom(
        const Offset(195, 440),
        const Offset(0, 160),
        1200,
      );
      await tester.pumpAndSettle();
      expect(of('client.ui.dragged').single['outcome'], 'closed');
      expect(last('city.closed')['by'], 'drag');
      expect(last('city.closed')['city'], 'Buffalo');
      expect(last('city.closed')['open_ms'], isA<int>());
      // The globe closes it too.
      globe.tap('Buffalo');
      await tester.pumpAndSettle();
      expect(last('city.opened')['from'], 'bar');
      globe.tap(null);
      await tester.pumpAndSettle();
      expect(last('city.closed')['by'], 'globe');
    });

    testWidgets('the filter, the guess, the week', (tester) async {
      await start(tester);
      game.setFilter(Metric.snow);
      expect(last('filter.changed'), {'metric': 'snow', 'before': 'all'});
      game.showGuess(true);
      expect(last('guess.toggled'), {'open': true, 'side': 'mine'});
      game.toggleGuess(false, 'scrim');
      expect(last('guess.toggled'), {'open': false, 'by': 'scrim'});
      game.setWeekMenu(true);
      expect(last('week_menu.opened'), {'menu': 'app'});
      final before = game.shown!.week;
      await game.selectWeek(before - 1);
      await tester.pumpAndSettle();
      expect(last('week.selected'), {
        'chosen_week': before - 1,
        'before': before,
        'chosen_past': true,
        'changed': true,
      });
    });

    testWidgets('the rows sheet: only what a person did', (tester) async {
      await start(tester);
      expect(names(), isEmpty);
      expect(did.where((event) => event.$1 == 'client.sheet.resized'), isEmpty);
      // Another week has another count of rows: no finger, no event.
      await game.selectWeek(game.shown!.week - 1);
      await tester.pumpAndSettle();
      expect(did.where((event) => event.$1 == 'client.sheet.resized'), isEmpty);
      await tester.drag(
        find.byKey(const ValueKey('rows-sheet')),
        const Offset(0, 500),
      );
      await tester.pumpAndSettle();
      expect(last('sheet.resized')['by'], 'drag');
      expect(last('sheet.resized')['detent'], 'handle');
      expect(last('sheet.resized')['from'], isNot('handle'));
      expect(of('client.ui.dragged').single['control'], 'week.rows_sheet');
      expect(of('client.ui.dragged').single['outcome'], 'handle');
      await tester.tap(find.byType(Grabber).first);
      await tester.pumpAndSettle();
      expect(last('sheet.resized'), {
        'detent': 'tall',
        'from': 'handle',
        'by': 'handle',
      });
    });

    testWidgets('My cities: a pick, a refusal, the swap sheet', (tester) async {
      await start(tester);
      game.show(GameTab.cities);
      final cities = game.league!.next.keys.toList();
      await game.pick(cities.first);
      expect(last('lineup.city_picked')['picked'], true);
      await game.pick(cities.first);
      expect(last('lineup.city_picked')['picked'], false);
      game
        ..open(GamePage.free)
        ..startSwap(game.free.first.name);
      expect(last('swap.started'), {
        'add_city': game.free.first.name,
        'from': 'free',
      });
      game.back();
      expect(last('swap.cancelled'), {'add_city': game.free.first.name});
    });

    testWidgets('a list that comes to rest is one event', (tester) async {
      await start(tester);
      game
        ..show(GameTab.cities)
        ..open(GamePage.all);
      await tester.pumpAndSettle();
      events.clear();
      await tester.dragFrom(const Offset(195, 600), const Offset(0, -300));
      await tester.pumpAndSettle();
      final scrolled = of('client.ui.scrolled').single;
      expect(scrolled['control'], 'page.list');
      expect(scrolled['from'], 0);
      expect(scrolled['to'], greaterThan(200));
      expect(scrolled['percent'], isA<int>());
    });

    testWidgets('a hold on the day bars is one event at release', (
      tester,
    ) async {
      await tester.pumpWidget(
        inApp(
          const SizedBox(
            width: 350,
            child: DayBars(
              metric: Metric.temperature,
              daily: [41.2, 47.3, 39.8, 35.1, 36, 44.4, null],
              normal: 41.2,
              today: 6,
            ),
          ),
        ),
      );
      final at = tester.getRect(find.byType(DayBars));
      Offset day(int i) =>
          Offset(at.left + at.width * (i + 0.5) / 7, at.center.dy);
      final finger = await tester.startGesture(day(1));
      await tester.pump(const Duration(milliseconds: 300));
      await finger.moveTo(day(3));
      await tester.pump();
      expect(events, isEmpty);
      await finger.up();
      await tester.pump();
      final held = of('client.ui.held').single;
      expect(held['control'], 'city.day_bars');
      expect(held['metric'], 'temperature');
      expect(held['days_seen'], 2);
    });

    testWidgets('a field says that it changed, and a code never its text', (
      tester,
    ) async {
      final code = TextEditingController();
      final name = TextEditingController();
      addTearDown(code.dispose);
      addTearDown(name.dispose);
      Widget page({required bool fields}) => inApp(
        Column(
          children: [
            if (fields) ...[
              InputField(id: 'join.code', label: 'Code', controller: code),
              InputField(
                id: 'you.name',
                label: 'Name',
                controller: name,
                record: true,
                onSubmitted: (_) {},
              ),
            ],
            const Focus(autofocus: true, child: SizedBox(height: 40)),
          ],
        ),
      );
      await tester.pumpWidget(page(fields: true));
      await tester.tap(find.byType(InputField).first);
      await tester.pump();
      await tester.enterText(find.byType(EditableText).first, 'K7M2QX');
      expect(of('client.field.edited'), isEmpty);
      // The cursor goes to the other field.
      await tester.tap(find.byType(InputField).last);
      await tester.pump();
      expect(of('client.field.edited').single, {
        'field': 'join.code',
        'length': 6,
        'changed': true,
        'by': 'blur',
      });
      expect('$events', isNot(contains('K7M2QX')));
      // The keyboard's action sends a name: its text may be in the record.
      events.clear();
      await tester.enterText(find.byType(EditableText).last, 'Sam');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(of('client.field.edited').single, {
        'field': 'you.name',
        'length': 3,
        'changed': true,
        'by': 'submit',
        'value': 'Sam',
      });
      // The page goes on while the cursor is still in the field, as after
      // a tap on its button: the text that no record has yet is recorded.
      events.clear();
      await tester.enterText(find.byType(EditableText).last, 'Sam B');
      await tester.pumpWidget(page(fields: false));
      expect(of('client.field.edited').single, {
        'field': 'you.name',
        'length': 5,
        'changed': true,
        'by': 'leave',
        'value': 'Sam B',
      });
    });
  });

  group('the way in', () {
    late FakeSource source;
    late DebugTracker tracker;

    Session session0({Future<String?> Function()? pickPhoto}) {
      source = FakeSource();
      tracker = DebugTracker();
      final session = Session(
        source: source,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        tracker: tracker,
        pickPhoto: pickPhoto,
      );
      addTearDown(session.dispose);
      return session;
    }

    List<String> made() => [for (final event in tracker.events) event.event];

    test('no connection, then Try again', () async {
      final session = session0();
      source.offline = true;
      await session.begin();
      expect(tracker.events.last.event, 'client.page.viewed');
      expect(tracker.events.last.properties, {'page': 'stalled'});
      source.offline = false;
      await session.begin();
      expect(made(), contains('client.start.retried'));
      expect(made(), contains('client.auth.signed_in'));
    });

    test('Google: started, then cancelled', () async {
      final session = session0();
      await session.begin();
      source.googleCancels = true;
      await session.google();
      expect(
        made(),
        containsAllInOrder([
          'client.auth.google_started',
          'client.auth.google_cancelled',
        ]),
      );
      expect(made(), isNot(contains('client.auth.google_linked')));
    });

    test('a photo picker that closes with no photo', () async {
      final session = session0(pickPhoto: () async => null);
      await session.begin();
      expect(await session.pickSystemPhoto(), isNull);
      expect(
        made(),
        containsAllInOrder([
          'client.photo.picker_opened',
          'client.photo.cancelled',
        ]),
      );
    });

    test('a look around, and out of it', () async {
      final session = session0();
      await session.begin();
      session.lookAround();
      expect(tracker.events.last.event, 'client.sample.opened');
      expect(tracker.events.last.properties, {'from': 'welcome'});
      session.leave();
      expect(made(), contains('client.sample.left'));
    });

    testWidgets('a form that refuses says which field and why', (tester) async {
      usePhone(tester);
      final session = session0()..stage = Stage.join;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view),
            child: OnboardingPage(session: session),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join league'));
      await tester.pump();
      expect(of('client.form.refused').single, {
        'field': 'join.code',
        'reason': 'empty',
        'length': 0,
      });
      expect(of('client.ui.tapped').single['control'], 'join.join');
    });
  });
}
