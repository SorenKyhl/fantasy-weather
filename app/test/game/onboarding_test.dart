import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/backend_repository.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/game_controller.dart';
import 'package:fantasy_weather/game/onboarding.dart';
import 'package:fantasy_weather/game/shell.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

/// The screens themselves in the cases that a friend hits on day one.
void main() {
  setUpAll(loadFonts);

  late FakeSource source;

  ApiClient api(http.Response Function(http.Request) answer) => ApiClient(
    base: Uri.parse('http://api.test'),
    token: source.token,
    client: MockClient((request) async => answer(request)),
  );

  Future<Session> open(WidgetTester tester, {Account? who}) async {
    usePhone(tester);
    source = FakeSource()..who = who;
    final session = Session(
      source: source,
      api: api((_) => http.Response('{}', 200)),
    );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view),
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => OnboardingPage(session: session),
          ),
        ),
      ),
    );
    return session;
  }

  testWidgets('no connection at the first launch: a line and Try again', (
    tester,
  ) async {
    final session = await open(tester);
    source.offline = true;
    await session.begin();
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t reach the server. Check the connection.'),
      findsOneWidget,
    );
    // Nothing else to tap: no welcome that cannot work.
    expect(find.text('Start a league'), findsNothing);
    // Still no connection: the page stays, and the tap is not lost.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    source.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Start a league'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a person with a league and no connection stays signed in', (
    tester,
  ) async {
    final session = await open(
      tester,
      who: const Account(uid: 'seed-soren', anonymous: false),
    );
    source.docs['users/seed-soren'] = {
      'leagues': {
        'fisher-hall': {'role': 'owner', 'team_id': 'team-1'},
      },
    };
    source.offline = true;
    await session.begin();
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(session.account!.uid, 'seed-soren');
    source.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    // The league opens: the way in shows nothing more.
    expect(session.stage, Stage.playing);
    expect(session.account!.uid, 'seed-soren');
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('an account that the backend no longer has sees the welcome', (
    tester,
  ) async {
    final session = await open(
      tester,
      who: const Account(uid: 'seed-soren', anonymous: false),
    );
    source.gone = true;
    await session.begin();
    await tester.pumpAndSettle();
    expect(find.text('Start a league'), findsOneWidget);
    expect(find.text('Look around first'), findsOneWidget);
    expect(session.account!.anonymous, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Leave league asks once, only where it deletes the league', (
    tester,
  ) async {
    final session = await open(
      tester,
      who: const Account(uid: 'anonymous-1', anonymous: false),
    );
    source.docs['leagues/porch'] = {
      'name': 'Porch',
      'size': 2,
      'status': 'forming',
      'invite_code': 'K7M2QX',
      'created_by_uid': 'anonymous-1',
      'draft_picks': <Object>[],
    };
    source.docs['leagues/porch/teams/team-1'] = {'name': 'Mob', 'seat': 0};
    source.docs['users/anonymous-1'] = {
      'leagues': {
        'porch': {'role': 'owner', 'team_id': 'team-1'},
      },
    };
    await session.begin();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave league'));
    await tester.pumpAndSettle();
    // Alone in the league: one question that names the league and what
    // goes, and a button that says what it does.
    expect(find.text('DELETE'), findsOneWidget);
    expect(find.textContaining('You can’t undo this.'), findsOneWidget);
    expect(find.text('Delete league'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Leave league'), findsOneWidget);
    expect(session.stage, Stage.lobby);
    // With a second team in, the seat is free again: no question.
    source.docs['leagues/porch/teams/team-2'] = {'name': 'Line', 'seat': 1};
    source.changed();
    await tester.pumpAndSettle();
    source.docs['users/anonymous-1'] = {'leagues': <String, Object>{}};
    await tester.tap(find.text('Leave league'));
    await tester.pumpAndSettle();
    expect(find.text('Delete league'), findsNothing);
    expect(find.text('Start a league'), findsOneWidget);
  });

  testWidgets('a lineup change after the lock says so, and changes nothing', (
    tester,
  ) async {
    usePhone(tester);
    source = FakeSource();
    final repository = BackendLeagueRepository(
      source: source,
      api: api(
        (_) => http.Response(
          '{"code":"lineup/locked","userMessage":"Week 5 is locked.",'
          '"ref":"R-7K2M9QXA"}',
          409,
        ),
      ),
      leagueId: 'fisher-hall',
      myTeam: 'team-1',
    );
    final game = GameController(repository: repository, globe: FakeGlobe());
    addTearDown(game.dispose);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view),
          child: ListenableBuilder(
            listenable: game,
            builder: (context, _) => GameShell(
              game: game,
              background: const ColoredBox(color: Color(0xff000000)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    game.show(GameTab.cities);
    await tester.pumpAndSettle();
    final before = game.league!.next;
    // Miami sits out and Phoenix has a temp place.
    await tester.tap(find.text('Miami').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phoenix').hitTestable());
    await tester.pumpAndSettle();
    // The sentence alone: the reference is for the log, not the person.
    expect(find.text('Week 5 is locked.'), findsOneWidget);
    expect(find.textContaining('R-7K2M9QXA'), findsNothing);
    expect(find.text('Saved'), findsNothing);
    expect(game.league!.next, before);
    // The person can go on: another tab, and back.
    game.show(GameTab.week);
    await tester.pumpAndSettle();
    expect(find.textContaining('is locked'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
