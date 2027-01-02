// The way into a league by a code or a link: the six boxes, what a link
// does in each state of the app, the lobby's code, and the names that the
// app offers.
import 'dart:convert';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/game/design/design.dart';
import 'package:fantasy_weather/game/onboarding.dart';
import 'package:fantasy_weather/game/team_names.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  late FakeSource source;
  late DebugTracker tracker;
  late List<http.Request> calls;
  late http.Response Function(http.Request) answer;
  final events = <(String, Map<String, Object>)>[];

  setUp(() {
    events.clear();
    Telemetry.sink = (name, properties) => events.add((name, properties));
  });
  tearDown(() => Telemetry.sink = null);

  Session make({Account? who}) {
    source = FakeSource()..who = who;
    tracker = DebugTracker();
    calls = [];
    answer = (_) => http.Response('{}', 200);
    final session = Session(
      source: source,
      api: ApiClient(
        base: Uri.parse('http://api.test'),
        token: source.token,
        client: MockClient((request) async {
          calls.add(request);
          return answer(request);
        }),
      ),
      tracker: tracker,
    );
    addTearDown(session.dispose);
    return session;
  }

  Future<void> show(WidgetTester tester, Session session) async {
    usePhone(tester);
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
  }

  http.Response refused(String code, String sentence, int status) =>
      http.Response.bytes(
        utf8.encode(
          '{"code":"$code","userMessage":"$sentence","ref":"R-FTJA4WLP"}',
        ),
        status,
      );

  const signedIn = Account(uid: 'u1', anonymous: false, name: 'Sam Rivers');

  test('the code in a link, in a code alone, and in a message', () {
    expect(Session.codeIn('https://x.web.app/j/k7m2qx'), 'K7M2QX');
    expect(Session.codeIn('fantasysnowfall://j/K7M2QX'), 'K7M2QX');
    expect(Session.codeIn('/j/K7M2QX?utm=1'), 'K7M2QX');
    expect(Session.codeIn(' k7m-2qx '), 'K7M2QX');
    // No code has 0, 1, I, L or O.
    expect(Session.codeIn('K0M1QO'), 'KMQ');
    expect(
      Session.codeIn(
        'Join my Fantasy Snowfall league “Porch”: https://x.web.app/j/K7M2QX\n'
        'Invite code: K7M2QX',
      ),
      'K7M2QX',
    );
    expect(Session.codeIn('Sunday plan. Invite code: K7M2QX'), 'K7M2QX');
    expect(Session.codeIn('Nothing of that kind in this text'), '');
  });

  test(
    'a link before sign-in: sign in, the name, then the code filled',
    () async {
      final session = make()..openLink('/j/K7M2QX', cold: true);
      // Nothing moves before the backend's first answer.
      expect(session.stage, Stage.loading);
      await session.begin();
      expect(session.stage, Stage.signIn);
      expect(session.intent, Goal.join);
      await session.google();
      expect(session.stage, Stage.you);
      await session.saveYou('Sam', 'Squall Line');
      expect(session.stage, Stage.join);
      expect(session.invited, 'K7M2QX');
      final opened = tracker.events
          .where((event) => event.event == 'client.invite.link_opened')
          .single;
      expect(opened.properties, {
        'cold': true,
        'signed_in': false,
        'valid': true,
        'in_league': false,
      });
      // Neither the link nor the code is in any record.
      expect(
        jsonEncode([for (final e in tracker.events) e.properties]),
        isNot(contains('K7M2QX')),
      );
    },
  );

  test(
    'a link while the app runs: from the welcome, and from the sample',
    () async {
      final session = make(who: signedIn);
      await session.begin();
      expect(session.stage, Stage.welcome);
      session.openLink(
        'https://fantasy-snowfall-dev.web.app/j/K7M2QX',
        cold: false,
      );
      // The team has no name yet.
      expect(session.stage, Stage.you);
      await session.saveYou('Sam', 'Squall Line');
      expect(session.stage, Stage.join);
      // With both names, a new link goes straight to the code page.
      session.back();
      session.openLink('fantasysnowfall://j/ABCDEF', cold: false);
      expect(session.stage, Stage.join);
      expect(session.invited, 'ABCDEF');
      // From a look around the sample league.
      session.lookAround();
      await pumpEventQueue();
      expect(session.looking, isTrue);
      session.openLink('/j/K7M2QX', cold: false);
      expect(session.looking, isFalse);
      expect(session.stage, Stage.join);
      // Not a link of ours: nothing.
      session.openLink('/settings', cold: false);
      expect(session.invited, 'K7M2QX');
    },
  );

  test('a link that starts the app for a signed-in person says so', () async {
    // In a league: the record waits for the start, then says both facts.
    final member = make(who: signedIn);
    source.docs['users/u1'] = {
      'leagues': {
        'fisher-hall': {'team_id': 'team-1'},
      },
    };
    member.openLink('/j/K7M2QX', cold: true);
    expect(tracker.events, isEmpty);
    await member.begin();
    await pumpEventQueue();
    expect(
      tracker.events
          .singleWhere((e) => e.event == 'client.invite.link_opened')
          .properties,
      {'cold': true, 'signed_in': true, 'valid': true, 'in_league': true},
    );
    expect(member.invited, '');
    expect(member.leagueId, 'fisher-hall');
    // Signed in, no league: to the name page, with the code kept.
    final free = make(who: signedIn)..openLink('/j/K7M2QX', cold: true);
    await free.begin();
    expect(
      tracker.events
          .singleWhere((e) => e.event == 'client.invite.link_opened')
          .properties,
      {'cold': true, 'signed_in': true, 'valid': true, 'in_league': false},
    );
    expect(free.stage, Stage.you);
    expect(free.invited, 'K7M2QX');
  });

  test('a link for a person who is in a league does nothing', () async {
    final session = make(who: signedIn);
    source.docs['users/u1'] = {
      'leagues': {
        'fisher-hall': {'team_id': 'team-1'},
      },
    };
    await session.begin();
    await pumpEventQueue();
    final before = session.stage;
    session.openLink('/j/K7M2QX', cold: false);
    expect(session.stage, before);
    expect(session.invited, '');
    expect(tracker.events.last.properties, containsPair('in_league', true));
  });

  testWidgets(
    'six boxes: capitals, only a code’s characters, the last one joins',
    (tester) async {
      final session = make(who: signedIn);
      await session.begin();
      session.want(Goal.join);
      await session.saveYou('Sam', 'Squall Line');
      await show(tester, session);
      await tester.pumpAndSettle();
      expect(find.byType(CodeBoxes), findsOneWidget);
      // The keyboard is up with no tap, in capitals.
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
      expect(field.textCapitalization, TextCapitalization.characters);
      answer = (_) => refused(
        'league/invite_not_found',
        'That code did not work. Check it and try again.',
        404,
      );
      // Small letters, a space, and an O that no code has.
      await tester.enterText(find.byType(EditableText), 'k7m o2q');
      await tester.pump();
      expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).code, 'K7M2Q');
      expect(calls.where((call) => call.url.path == '/leagues/join'), isEmpty);
      await tester.enterText(find.byType(EditableText), 'K7M2Qx');
      await tester.pumpAndSettle();
      final sent = calls.lastWhere((call) => call.url.path == '/leagues/join');
      expect((jsonDecode(sent.body) as Map)['invite_code'], 'K7M2QX');
      // The sentence alone: no reference for the person.
      expect(
        find.text('That code did not work. Check it and try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('R-FTJA4WLP'), findsNothing);
      expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).error, isTrue);
      // A change takes the sentence away.
      await tester.enterText(find.byType(EditableText), 'K7M2Q');
      await tester.pumpAndSettle();
      expect(find.textContaining('did not work'), findsNothing);
      // A short code and the button: what to do, and no call.
      final before = calls.length;
      await tester.tap(find.text('Join league'));
      await tester.pumpAndSettle();
      expect(find.text('Enter all 6 characters.'), findsOneWidget);
      expect(calls.length, before);
      // The record has the field and a length, never the code.
      expect(
        jsonEncode([for (final e in events) e.$2]),
        isNot(contains('K7M')),
      );
      expect(events.where((e) => e.$1 == 'client.form.refused').last.$2, {
        'field': 'join.code',
        'reason': 'too_short',
        'length': 5,
      });
    },
  );

  testWidgets('Paste code takes a whole message and fills every box', (
    tester,
  ) async {
    final session = make(who: signedIn);
    await session.begin();
    session.want(Goal.join);
    await session.saveYou('Sam', 'Squall Line');
    await show(tester, session);
    await tester.pumpAndSettle();
    var clip =
        'Join my league: https://x.web.app/j/k7m2qx\nInvite code: K7M2QX';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, dynamic>{'text': clip}
          : null,
    );
    // The page stays: no league has this code.
    answer = (_) => refused('league/invite_not_found', 'No.', 404);
    await tester.tap(find.text('Paste code'));
    await tester.pumpAndSettle();
    expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).code, 'K7M2QX');
    expect((jsonDecode(calls.last.body) as Map)['invite_code'], 'K7M2QX');
    expect(events.where((e) => e.$1 == 'client.invite.pasted').single.$2, {
      'length': 6,
      'full': true,
    });
    clip = 'See you on Sunday at noon, bring snacks';
    await tester.tap(find.text('Paste code'));
    await tester.pumpAndSettle();
    expect(find.text('No code to paste. Copy the code first.'), findsOneWidget);
  });

  testWidgets('a link opens the code page with its code in the boxes', (
    tester,
  ) async {
    final session = make(who: signedIn);
    await session.begin();
    session.want(Goal.join);
    await session.saveYou('Sam', 'Squall Line');
    await show(tester, session);
    await tester.pumpAndSettle();
    session.openLink('/j/K7M2QX', cold: false);
    await tester.pumpAndSettle();
    expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).code, 'K7M2QX');
  });

  testWidgets('the lobby: the code in boxes, a copy that says so, one Share', (
    tester,
  ) async {
    final haptics = <String>[];
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add('${call.arguments}');
        }
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    String? shared;
    await tester.pumpWidget(
      inApp(
        CodeCard(
          code: 'K7M2QX',
          onCopy: () => Clipboard.setData(const ClipboardData(text: 'K7M2QX')),
          onShare: () => shared = 'link',
        ),
      ),
    );
    expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).length, 6);
    await tester.tap(find.bySemanticsLabel('Copy the code'));
    await tester.pump();
    expect(copied, 'K7M2QX');
    expect(haptics, isNotEmpty);
    expect(find.bySemanticsLabel('Copied'), findsOneWidget);
    // The check mark goes back to the copy icon.
    await tester.pump(CodeCard.shows);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Copy the code'), findsOneWidget);
    await tester.tap(find.text('Share invite link'));
    expect(shared, 'link');
    final box = tester.getRect(find.text('Share invite link'));
    expect(box.width, lessThan(390));
    expect(
      tester.getRect(find.byType(PillButton)).width,
      tester.getRect(find.byType(CodeCard)).width - 32,
    );
  });

  test('the invite link starts where the server says', () async {
    final session = make(who: signedIn);
    source.docs['app_config/mobile'] = {
      ...?source.docs['app_config/mobile'],
      'invite_url_base': 'https://play.example/j/',
    };
    source.docs['leagues/porch'] = {
      'name': 'Porch',
      'size': 2,
      'status': 'forming',
      'invite_code': 'K7M2QX',
    };
    source.docs['users/u1'] = {
      'leagues': {
        'porch': {'team_id': 'team-1'},
      },
    };
    await session.begin();
    await pumpEventQueue();
    expect(session.inviteLink, 'https://play.example/j/K7M2QX');
    expect(session.inviteText, contains('https://play.example/j/K7M2QX'));
  });

  group('the team name', () {
    Future<Session> you(
      WidgetTester tester,
      http.Response Function(http.Request) server,
    ) async {
      final session = make(who: signedIn);
      answer = server;
      await session.begin();
      session.want(Goal.start);
      session.next();
      await show(tester, session);
      return session;
    }

    String team(WidgetTester tester) => tester
        .widgetList<EditableText>(find.byType(EditableText))
        .last
        .controller
        .text;

    testWidgets('is there at once, then the server’s pun takes its place', (
      tester,
    ) async {
      await you(
        tester,
        (request) => request.url.path == '/team-names/suggest'
            ? http.Response(
                '{"team_name":"Rivers of Rain","source":"model"}',
                200,
              )
            : http.Response('{}', 200),
      );
      await tester.pumpAndSettle();
      expect(team(tester), 'Rivers of Rain');
      final sent = calls.singleWhere(
        (call) => call.url.path == '/team-names/suggest',
      );
      expect(jsonDecode(sent.body), {
        'name': 'Sam Rivers',
        'not_these': ['Sam’s Flurries'],
      });
      expect(
        [
          for (final e in events)
            if (e.$1 == 'client.team_name.suggested') e.$2['source'],
        ],
        ['local', 'server'],
      );
    });

    testWidgets('stays the person’s own once they type', (tester) async {
      final session = make(who: signedIn);
      await session.begin();
      session
        ..teamName = ''
        ..want(Goal.start)
        ..next();
      answer = (request) => request.url.path == '/team-names/suggest'
          ? http.Response(
              '{"team_name":"Rivers of Rain","source":"model"}',
              200,
            )
          : http.Response('{}', 200);
      await show(tester, session);
      // The person types before the server's name comes.
      await tester.enterText(find.byType(EditableText).last, 'My Own Name');
      await tester.pumpAndSettle();
      expect(team(tester), 'My Own Name');
    });

    testWidgets('another name from the button, also with no server', (
      tester,
    ) async {
      await you(
        tester,
        (request) => request.url.path == '/team-names/suggest'
            ? refused('team_name/too_many', 'Too many.', 429)
            : http.Response('{}', 200),
      );
      await tester.pumpAndSettle();
      final first = team(tester);
      expect(first, NameIdeas.team('Sam Rivers', 0));
      await tester.tap(find.bySemanticsLabel('Another team name'));
      await tester.pumpAndSettle();
      final second = team(tester);
      expect(second, isNot(first));
      expect(Session.nameProblem(second), isNull);
      // No sentence of an error for the person.
      expect(find.textContaining('Too many'), findsNothing);
    });

    test('every name of the list fits a row', () {
      for (final person in [
        'Sam Rivers',
        'Bartholomew Featherstonehaugh',
        '',
      ]) {
        final seen = <String>{};
        for (var n = 0; n < 12; n++) {
          final name = NameIdeas.team(person, n, not: seen);
          expect(Session.nameProblem(name), isNull, reason: '$person: $name');
          seen.add(name);
        }
      }
      for (final name in NameIdeas.leagues) {
        expect(Session.nameProblem(name), isNull);
      }
    });
  });

  testWidgets('name a league: a chip fills the field, the count steps', (
    tester,
  ) async {
    final session = make(who: signedIn);
    await session.begin();
    session.want(Goal.start);
    await session.saveYou('Sam', 'Squall Line');
    await show(tester, session);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Snow Day Society'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'Snow Day Society',
    );
    expect(find.bySemanticsLabel('8 players'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Fewer players'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('6 players'), findsOneWidget);
    // At the end of the list the plus does nothing.
    await tester.tap(find.bySemanticsLabel('More players'));
    await tester.tap(find.bySemanticsLabel('More players'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('8 players'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('About players'));
    await tester.pumpAndSettle();
    expect(find.textContaining('one team of 8 cities'), findsOneWidget);
    answer = (_) => http.Response('{"league_id":"porch","team_id":"t1"}', 201);
    await tester.tap(find.bySemanticsLabel('Fewer players'));
    await tester.tap(find.text('Create league'));
    await tester.pumpAndSettle();
    final made = calls.lastWhere((call) => call.url.path == '/leagues');
    expect(jsonDecode(made.body), {
      'name': 'Snow Day Society',
      'team_name': 'Squall Line',
      'size': 6,
    });
  });
}
