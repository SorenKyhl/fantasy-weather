import 'dart:convert';
import 'dart:io';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/device.dart';
import 'package:fantasy_weather/game/backend/session.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/backend/tracker.dart';
import 'package:fantasy_weather/globe/cast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

void main() {
  late FakeSource source;
  late List<http.Request> calls;
  late http.Response Function(http.Request) answer;

  late DebugTracker tracker;
  late Directory folder;
  late File picked;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('session-test');
    picked = File('${folder.path}/picked.jpg')..writeAsBytesSync([1, 2, 3, 4]);
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  Session open({Account? who}) {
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
      pickPhoto: () async => picked.path,
      photoFile: File('${folder.path}/profile-photo.jpg'),
    );
    addTearDown(session.dispose);
    return session;
  }

  /// A league of two that waits for its second team.
  void formLeague({String status = 'forming', List<Object> picks = const []}) {
    source.docs['leagues/porch'] = {
      'name': 'Porch Forecasters',
      'size': 2,
      'status': status,
      'invite_code': '0123456789abcdef0123456789abcdef',
      'created_by_uid': 'anonymous-1',
      'season_start_date': '2027-01-04',
      'city_ids': ['buffalo', 'denver', 'miami', 'seattle'],
      'draft_picks': picks,
      'current_week': 0,
    };
    source.docs['leagues/porch/teams/team-1'] = {
      'name': 'Lake Effect Mob',
      'seat': 0,
      'owner_uid': 'anonymous-1',
    };
  }

  test(
    'the person’s own moments: a league, a turn, a pick, a friend',
    () async {
      final session = open();
      final moments = <(String, Map<String, Object>)>[];
      session.onMoment = (kind, about) => moments.add((kind, about));
      await session.begin();
      await session.google();
      // A choice of character is no moment: the character answers in
      // its own circle.
      session.choose(CastModel.penguinAvatar);
      expect(moments, isEmpty);
      formLeague();
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      final again = open(
        who: const Account(uid: 'anonymous-1', anonymous: false),
      )..onMoment = (kind, about) => moments.add((kind, about));
      formLeague();
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      await again.begin();
      await pumpEventQueue();
      expect(again.stage, Stage.lobby);
      moments.clear();
      // A friend takes the second seat.
      source.docs['leagues/porch/teams/team-2'] = {
        'name': 'Squall Line',
        'seat': 1,
      };
      source.changed();
      await pumpEventQueue();
      expect(moments.single.$1, 'friend_arrived');
      expect(moments.single.$2, {
        'name': 'Squall Line',
        'model': 'snowmanAvatar',
      });
      // The draft starts, and the first turn is mine: one time.
      moments.clear();
      formLeague(status: 'drafting');
      source.changed();
      await pumpEventQueue();
      source.changed();
      await pumpEventQueue();
      expect(moments.single.$1, 'your_turn');
      expect(moments.single.$2, {'pick': 1});
    },
  );

  test('first launch: no name, no league, the welcome', () async {
    final session = open();
    await session.begin();
    expect(session.account!.anonymous, isTrue);
    expect(session.stage, Stage.welcome);
  });

  test('a person with a league goes straight to it', () async {
    final session = open(
      who: const Account(uid: 'seed-soren', anonymous: false),
    );
    source.docs['users/seed-soren'] = {
      'display_name': 'Soren',
      'leagues': {
        'fisher-hall': {'role': 'owner', 'team_id': 'team-1'},
      },
    };
    await session.begin();
    await pumpEventQueue();
    expect(session.stage, Stage.playing);
    expect(session.repository, isNotNull);
    expect(session.displayName, 'Soren');
    expect(
      (await session.repository!.watch().first).home.name,
      'Lake Effect Mob',
    );
  });

  test('a look around opens the sample league with no sign-in', () async {
    final session = open();
    await session.begin();
    session.lookAround();
    await pumpEventQueue();
    expect(session.stage, Stage.playing);
    expect(session.looking, isTrue);
    expect(session.account!.anonymous, isTrue);
    expect(calls, isEmpty);
    // The sample league cannot be changed, and the app says so itself.
    final sub = session.repository!.watch().listen((_) {});
    addTearDown(sub.cancel);
    await pumpEventQueue();
    await expectLater(
      session.repository!.exchange('Miami', 'Phoenix'),
      throwsA(
        isA<ApiFailure>().having(
          (f) => f.userMessage,
          'sentence',
          'The sample league can’t be changed.',
        ),
      ),
    );
    expect(calls, isEmpty);
    session.leave();
    expect(session.stage, Stage.welcome);
    expect(session.repository, isNull);
  });

  test('start a league: rules, sign-in, name, create, the lobby', () async {
    final session = open();
    await session.begin();
    session.want(Goal.start);
    expect(session.stage, Stage.rules);
    session.next();
    // Only now does the app ask for an account.
    expect(session.stage, Stage.signIn);
    await session.google();
    expect(session.account!.anonymous, isFalse);
    expect(session.stage, Stage.you);
    expect(session.displayName, 'Sam');

    expect(Session.nameProblem('  '), 'Enter a name.');
    expect(
      Session.nameProblem('A name of twenty-one!'),
      'Use 20 characters or fewer.',
    );
    expect(Session.nameProblem('Sam'), isNull);
    await session.saveYou(' Sam ', ' Lake Effect Mob ');
    expect(calls.single.url.path, '/me');
    expect(jsonDecode(calls.single.body), {'display_name': 'Sam'});
    expect(session.stage, Stage.start);

    answer = (request) {
      formLeague();
      return http.Response(
        '{"league_id":"porch","team_id":"team-1","size":2,'
        '"invite_code":"0123456789abcdef0123456789abcdef"}',
        201,
      );
    };
    await session.create(' Porch Forecasters ', 2);
    expect(jsonDecode(calls.last.body), {
      'name': 'Porch Forecasters',
      'team_name': 'Lake Effect Mob',
      'size': 2,
    });
    await pumpEventQueue();
    expect(session.stage, Stage.lobby);
    expect(session.owner, isTrue);
    expect(session.full, isFalse);
    expect(session.inviteCode, hasLength(32));

    // The second team joins: the league is full and the owner can start.
    source.docs['leagues/porch/teams/team-2'] = {
      'name': 'Squall Line',
      'seat': 1,
      'owner_uid': 'other',
    };
    source.changed();
    await pumpEventQueue();
    expect(session.full, isTrue);
    await session.startDraft();
    expect(calls.last.url.path, '/leagues/porch/draft/start');
    // Each step left one event, after the API confirmed it.
    expect(tracker.uid, 'anonymous-1');
    expect(
      [for (final e in tracker.events) e.event],
      [
        'client.auth.signed_in',
        'client.page.viewed',
        'client.page.viewed',
        'client.page.viewed',
        'client.auth.google_started',
        'client.auth.google_linked',
        'client.page.viewed',
        'client.user.renamed',
        'client.page.viewed',
        'client.league.created',
        'client.page.viewed',
        'client.draft.started',
      ],
    );
    expect(
      [
        for (final e in tracker.events)
          if (e.event == 'client.page.viewed') e.properties['page'],
      ],
      ['welcome', 'rules', 'signIn', 'you', 'start', 'lobby'],
    );
  });

  test(
    'the draft: seats in order, and the other way each second round',
    () async {
      final session = open();
      await session.begin();
      await session.google();
      formLeague(status: 'drafting');
      source.docs['leagues/porch/teams/team-2'] = {
        'name': 'Squall Line',
        'seat': 1,
      };
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      final again = open(
        who: const Account(uid: 'anonymous-1', anonymous: false),
      );
      formLeague(status: 'drafting');
      source.docs['leagues/porch/teams/team-2'] = {
        'name': 'Squall Line',
        'seat': 1,
      };
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      await again.begin();
      await pumpEventQueue();
      expect(again.stage, Stage.draft);
      expect(again.myTurn, isTrue);
      expect(again.turnsUntilMine, 0);
      // The snowiest city of the pool is first.
      expect(again.freeCities.first.name, 'Buffalo');
      await again.pick(again.cityId('Buffalo'));
      expect(jsonDecode(calls.last.body), {'city_id': 'buffalo'});

      void picked(List<(String, String)> picks) {
        source.docs['leagues/porch'] = {
          ...source.docs['leagues/porch']!,
          'draft_picks': [
            for (final (team, city) in picks)
              {'team_id': team, 'city_id': city},
          ],
        };
        source.changed();
      }

      picked([('team-1', 'buffalo')]);
      await pumpEventQueue();
      expect(again.turn!.id, 'team-2');
      expect(again.myTurn, isFalse);
      expect(again.turnsUntilMine, 2);
      expect(again.freeCities.map((c) => c.name), isNot(contains('Buffalo')));
      // Round two turns round: team 2 picks twice in a row.
      picked([('team-1', 'buffalo'), ('team-2', 'denver')]);
      await pumpEventQueue();
      expect(again.turn!.id, 'team-2');
      picked([
        ('team-1', 'buffalo'),
        ('team-2', 'denver'),
        ('team-2', 'miami'),
      ]);
      await pumpEventQueue();
      expect(again.myTurn, isTrue);
      expect(again.myPicks, ['buffalo']);
    },
  );

  test('a code that matches no league says so, in the server’s words', () async {
    final session = open();
    await session.begin();
    session.want(Goal.join);
    await session.google();
    await session.saveYou('Sam', 'Squall Line');
    expect(session.stage, Stage.join);
    answer = (_) => http.Response.bytes(
      utf8.encode(
        '{"code":"league/invite_not_found",'
        '"userMessage":"That code doesn’t match a league.","ref":"R-ABCDEFGH"}',
      ),
      404,
    );
    await session.join(' ABC ');
    expect(jsonDecode(calls.last.body), {
      'invite_code': 'ABC',
      'team_name': 'Squall Line',
    });
    expect(session.failure!.code, 'league/invite_not_found');
    expect(session.failure!.userMessage, 'That code doesn’t match a league.');
    expect(session.stage, Stage.join);
    expect(session.busy, isFalse);
  });

  test('a sign-in that is gone leads back to the welcome', () async {
    final session = open();
    await session.begin();
    session.want(Goal.start);
    await session.google();
    answer = (_) => http.Response(
      '{"code":"auth/invalid_token","userMessage":"Sign in again.",'
      '"ref":"R-22222222"}',
      401,
    );
    await session.saveYou('Sam', 'Lake Effect Mob');
    // One more try with a new token, then the app starts again.
    expect(calls, hasLength(2));
    expect(session.stage, Stage.welcome);
    expect(session.account!.anonymous, isTrue);
    expect(session.failure!.signedOut, isTrue);
    expect(session.busy, isFalse);
  });

  test('a photo goes to the backend, and a character takes it back', () async {
    final session = open();
    await session.begin();
    session.want(Goal.start);
    await session.google();
    // The system's picker gives the bytes, and the crop page a picture.
    expect(await session.pickSystemPhoto(), [1, 2, 3, 4]);
    await session.setPhoto(Uint8List.fromList([1, 2, 3, 4]), source: 'system');
    expect(session.photo!.readAsBytesSync(), [1, 2, 3, 4]);
    expect(calls.single.method, 'PUT');
    expect(calls.single.url.path, '/me/photo');
    expect(jsonDecode(calls.single.body), {
      'image_base64': base64Encode([1, 2, 3, 4]),
    });
    session.choose(session.character);
    await pumpEventQueue();
    expect(session.photo, isNull);
    // The character goes to the backend, and the photo leaves it.
    expect(
      {for (final call in calls.skip(1)) '${call.method} ${call.url.path}'},
      {'PUT /me/character', 'DELETE /me/photo'},
    );
    expect(
      jsonDecode(calls.firstWhere((c) => c.url.path == '/me/character').body),
      {'character': 'snowman'},
    );
  });

  test('a photo that the server refuses says why', () async {
    final session = open();
    await session.begin();
    await session.google();
    answer = (_) => http.Response(
      '{"code":"photo/too_large","userMessage":"Use a smaller picture.",'
      '"ref":"R-33333333"}',
      413,
    );
    await session.setPhoto(Uint8List.fromList([1, 2]), source: 'library');
    expect(session.failure!.userMessage, 'Use a smaller picture.');
  });

  test('the lobby reads the managers’ pictures, and shares the code', () async {
    final session = open();
    await session.begin();
    await session.google();
    source.docs['users/anonymous-1'] = {
      'leagues': {
        'porch': {'role': 'owner', 'team_id': 'team-1'},
      },
    };
    formLeague();
    source.docs['leagues/porch'] = {
      ...source.docs['leagues/porch']!,
      'invite_code': 'K7M2QX',
    };
    source.docs['profiles/anonymous-1'] = {
      'photo': Uint8List.fromList([9, 8, 7]),
      'content_type': 'image/jpeg',
    };
    final again = open(
      who: const Account(uid: 'anonymous-1', anonymous: false),
    );
    source.docs['users/anonymous-1'] = {
      'leagues': {
        'porch': {'role': 'owner', 'team_id': 'team-1'},
      },
    };
    formLeague();
    source.docs['leagues/porch'] = {
      ...source.docs['leagues/porch']!,
      'invite_code': 'K7M2QX',
    };
    source.docs['profiles/anonymous-1'] = {
      'photo': Uint8List.fromList([9, 8, 7]),
      'content_type': 'image/jpeg',
    };
    await again.begin();
    await pumpEventQueue();
    expect(again.stage, Stage.lobby);
    expect(again.photos['team-1'], [9, 8, 7]);
    expect(
      again.inviteText,
      'Join my Fantasy Snowfall league “Porch Forecasters”: '
      'https://fantasy-snowfall-dev.web.app/j/K7M2QX\n'
      'Invite code: K7M2QX',
    );
  });

  test('a sign-in sheet that fails leaves a line with a reference', () async {
    final session = open();
    await session.begin();
    session.want(Goal.start);
    session.next();
    source.googleFails = true;
    await session.google();
    expect(session.stage, Stage.signIn);
    expect(session.failure!.userMessage, 'That didn’t work. Try again.');
    expect(session.failure!.ref, startsWith('C-'));
    expect(session.busy, isFalse);
  });

  group('what a friend hits on day one', () {
    test(
      'no connection at the first launch: one line, then Try again',
      () async {
        final session = open();
        source.offline = true;
        await session.begin();
        expect(session.stage, Stage.stalled);
        source.offline = false;
        await session.begin();
        expect(session.stage, Stage.welcome);
        expect(session.account!.anonymous, isTrue);
      },
    );

    test('no connection never signs a person out', () async {
      final session = open(
        who: const Account(uid: 'seed-soren', anonymous: false),
      );
      source.docs['users/seed-soren'] = {
        'leagues': {
          'fisher-hall': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      source.offline = true;
      await session.begin();
      expect(session.stage, Stage.stalled);
      expect(session.account!.uid, 'seed-soren');
      source.offline = false;
      await session.begin();
      await pumpEventQueue();
      expect(session.stage, Stage.playing);
      expect(session.account!.uid, 'seed-soren');
    });

    test('an account that the backend no longer has starts again', () async {
      final session = open(
        who: const Account(uid: 'seed-soren', anonymous: false),
      );
      source.docs['users/seed-soren'] = {
        'leagues': {
          'fisher-hall': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      source.gone = true;
      await session.begin();
      // Not the old person's league: a new start, with no name.
      expect(session.stage, Stage.welcome);
      expect(session.account!.anonymous, isTrue);
    });

    for (final (what, status, code, sentence) in [
      (
        'a wrong code',
        404,
        'league/invite_not_found',
        'That invite code is not valid.',
      ),
      ('a full league', 409, 'league/full', 'This league is full.'),
      (
        'five wrong codes',
        429,
        'league/too_many_attempts',
        'Too many wrong codes. Wait a few minutes, then try again.',
      ),
    ]) {
      test('$what: the server’s sentence, and the page stays', () async {
        final session = open();
        await session.begin();
        session.want(Goal.join);
        await session.google();
        await session.saveYou('Sam', 'Squall Line');
        answer = (_) => http.Response.bytes(
          utf8.encode(
            '{"code":"$code","userMessage":"$sentence","ref":"R-ABCDEFGH"}',
          ),
          status,
        );
        // Typed in lower case with a space: sent as it was typed.
        await session.join(' k7m 2qx ');
        expect(
          (jsonDecode(calls.last.body) as Map<String, dynamic>)['invite_code'],
          'k7m 2qx',
        );
        expect(session.failure!.userMessage, sentence);
        expect(session.stage, Stage.join);
        expect(session.busy, isFalse);
        // The way back is open.
        session.back();
        expect(session.stage, Stage.you);
        expect(session.failure, isNull);
      });
    }

    test(
      'a code of a league that the person is in opens that league',
      () async {
        final session = open();
        await session.begin();
        session.want(Goal.join);
        await session.google();
        await session.saveYou('Sam', 'Lake Effect Mob');
        formLeague();
        source.docs['users/anonymous-1'] = {
          'leagues': {
            'porch': {'role': 'owner', 'team_id': 'team-1'},
          },
        };
        answer = (_) => http.Response(
          '{"code":"league/already_member","userMessage":"You are in this '
          'league.","ref":"R-ABCDEFGH"}',
          409,
        );
        await session.join('K7M2QX');
        await pumpEventQueue();
        expect(session.stage, Stage.lobby);
        expect(session.failure, isNull);
      },
    );

    test(
      'a pick with no connection, or out of turn, changes nothing',
      () async {
        final session = open(
          who: const Account(uid: 'anonymous-1', anonymous: false),
        );
        formLeague(status: 'drafting');
        source.docs['leagues/porch/teams/team-2'] = {
          'name': 'Squall Line',
          'seat': 1,
        };
        source.docs['users/anonymous-1'] = {
          'leagues': {
            'porch': {'role': 'owner', 'team_id': 'team-1'},
          },
        };
        await session.begin();
        await pumpEventQueue();
        answer = (_) => throw http.ClientException('offline');
        await session.pick('buffalo');
        expect(session.failure!.code, 'client/no_answer');
        expect(session.stage, Stage.draft);
        expect(session.myPicks, isEmpty);
        answer = (_) => http.Response(
          '{"code":"draft/not_your_turn","userMessage":"It is not your '
          'turn.","ref":"R-ABCDEFGH"}',
          409,
        );
        await session.pick('buffalo');
        expect(session.failure!.userMessage, 'It is not your turn.');
        expect(session.busy, isFalse);
      },
    );

    test('the app killed in a lobby or a draft opens there again', () async {
      for (final (status, stage) in [
        ('forming', Stage.lobby),
        ('drafting', Stage.draft),
      ]) {
        final session = open(
          who: const Account(uid: 'anonymous-1', anonymous: false),
        );
        formLeague(status: status);
        source.docs['users/anonymous-1'] = {
          'leagues': {
            'porch': {'role': 'owner', 'team_id': 'team-1'},
          },
        };
        await session.begin();
        await pumpEventQueue();
        expect(session.stage, stage);
      }
    });

    test('a second phone on the account sees each pick of the first', () async {
      final a = open(who: const Account(uid: 'anonymous-1', anonymous: false));
      formLeague(status: 'drafting');
      source.docs['leagues/porch/teams/team-2'] = {
        'name': 'Squall Line',
        'seat': 1,
      };
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      final shared = source;
      final b = Session(
        source: shared,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: shared.token,
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      addTearDown(b.dispose);
      await a.begin();
      await b.begin();
      await pumpEventQueue();
      shared.docs['leagues/porch'] = {
        ...shared.docs['leagues/porch']!,
        'draft_picks': [
          {'team_id': 'team-1', 'city_id': 'buffalo'},
        ],
      };
      shared.changed();
      await pumpEventQueue();
      expect(a.myPicks, ['buffalo']);
      expect(b.myPicks, ['buffalo']);
      expect(b.myTurn, isFalse);
    });

    test('a lost connection at a call is not a lost account', () async {
      var fail = true;
      final api = ApiClient(
        base: Uri.parse('http://api.test'),
        token: ({bool fresh = false}) async =>
            fail ? throw const Offline() : 'token',
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      await expectLater(
        api.post('/leagues'),
        throwsA(
          isA<ApiFailure>()
              .having((f) => f.code, 'code', 'client/no_answer')
              .having((f) => f.signedOut, 'signed out', isFalse),
        ),
      );
      fail = false;
      expect(await api.post('/leagues'), isEmpty);
      final gone = ApiClient(
        base: Uri.parse('http://api.test'),
        token: ({bool fresh = false}) async => throw const AccountGone(),
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      await expectLater(
        gone.post('/leagues'),
        throwsA(isA<ApiFailure>().having((f) => f.signedOut, 'gone', isTrue)),
      );
      // The server refused the old token, and the SDK gives no new one
      // with an error that names no cause: the sign-in is gone too.
      final unclear = ApiClient(
        base: Uri.parse('http://api.test'),
        token: ({bool fresh = false}) async =>
            fresh ? throw Exception('internal-error') : 'old',
        client: MockClient(
          (_) async => http.Response(
            '{"code":"auth/invalid_token","userMessage":"Sign in again.",'
            '"ref":"R-22222222"}',
            401,
          ),
        ),
      );
      await expectLater(
        unclear.post('/leagues'),
        throwsA(isA<ApiFailure>().having((f) => f.signedOut, 'gone', isTrue)),
      );
      // The same server answer with no connection for the new token is
      // no answer: the person stays signed in.
      final dark = ApiClient(
        base: Uri.parse('http://api.test'),
        token: ({bool fresh = false}) async =>
            fresh ? throw const Offline() : 'old',
        client: MockClient(
          (_) async => http.Response(
            '{"code":"auth/invalid_token","userMessage":"Sign in again.",'
            '"ref":"R-22222222"}',
            401,
          ),
        ),
      );
      await expectLater(
        dark.post('/leagues'),
        throwsA(isA<ApiFailure>().having((f) => f.signedOut, 'gone', isFalse)),
      );
    });
  });

  group('leave a league in the lobby', () {
    Future<Session> lobby({bool second = false}) async {
      final session = open(
        who: const Account(uid: 'anonymous-1', anonymous: false),
      );
      formLeague();
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'porch': {'role': 'owner', 'team_id': 'team-1'},
        },
      };
      source.docs['leagues/porch/members/anonymous-1'] = {'role': 'owner'};
      if (second) {
        source.docs['leagues/porch/teams/team-2'] = {
          'name': 'Squall Line',
          'seat': 1,
        };
      }
      await session.begin();
      await pumpEventQueue();
      expect(session.stage, Stage.lobby);
      return session;
    }

    test('alone: to leave is to delete, and the app says so', () async {
      final session = await lobby();
      expect(session.leavingDeletes, isTrue);
      answer = (_) {
        // The backend deletes the league with its last person.
        source.docs.remove('leagues/porch');
        source.docs['users/anonymous-1'] = {'leagues': <String, Object>{}};
        return http.Response('{"league_deleted":true}', 200);
      };
      await session.leaveLeague();
      expect(calls.single.method, 'DELETE');
      expect(calls.single.url.path, '/leagues/porch/membership');
      await pumpEventQueue();
      expect(session.stage, Stage.welcome);
      expect(session.failure, isNull);
      expect(session.account!.anonymous, isFalse);
    });

    test('the league is gone already: left, with no error line', () async {
      final session = await lobby();
      // The server's first try deleted the league and its second try
      // answered "not found". The person's own list still names it.
      answer = (_) {
        source.docs.remove('leagues/porch');
        return http.Response(
          '{"code":"league/not_found","userMessage":"That league was not '
          'found.","ref":"R-XAP7JYUA"}',
          404,
        );
      };
      await session.leaveLeague();
      await pumpEventQueue();
      expect(session.stage, Stage.welcome);
      expect(session.failure, isNull);
      expect(session.leagueId, isNull);
      final left = tracker.events.lastWhere(
        (event) => event.event == 'client.league.left',
      );
      expect(left.properties, {'league_deleted': true, 'already_gone': true});
      expect(left.leagueId, 'porch');
      // Another refusal still shows its sentence.
      final other = await lobby();
      answer = (_) => http.Response(
        '{"code":"league/leave_after_draft","userMessage":"You can leave a '
        'league only before its draft starts.","ref":"R-22222222"}',
        409,
      );
      await other.leaveLeague();
      expect(other.failure!.code, 'league/leave_after_draft');
      expect(other.stage, Stage.lobby);
    });

    test('with another team in: the seat is free, with no question', () async {
      final session = await lobby(second: true);
      expect(session.leavingDeletes, isFalse);
      answer = (_) {
        source.docs['users/anonymous-1'] = {'leagues': <String, Object>{}};
        return http.Response('{"league_deleted":false}', 200);
      };
      await session.leaveLeague();
      expect(session.stage, Stage.welcome);
    });

    test('the owner left: the first joiner can start the draft', () async {
      final session = await lobby(second: true);
      source.docs['leagues/porch/members/anonymous-1'] = {'role': 'member'};
      source.changed();
      await pumpEventQueue();
      expect(session.owner, isFalse);
      // The backend hands the league on, and the lobby follows.
      source.docs['leagues/porch/members/anonymous-1'] = {'role': 'owner'};
      source.changed();
      await pumpEventQueue();
      expect(session.owner, isTrue);
    });

    test(
      'the league was deleted under a person: the start, no fault',
      () async {
        final session = await lobby();
        source.docs.remove('leagues/porch');
        source.docs['users/anonymous-1'] = {'leagues': <String, Object>{}};
        source.changed();
        await pumpEventQueue();
        expect(session.stage, Stage.welcome);
        expect(session.failure, isNull);
      },
    );

    test(
      'after the draft started the server says no, and the page stays',
      () async {
        final session = await lobby(second: true);
        answer = (_) => http.Response(
          '{"code":"league/leave_after_draft","userMessage":"You can leave a '
          'league only before its draft starts.","ref":"R-ABCDEFGH"}',
          409,
        );
        await session.leaveLeague();
        expect(
          session.failure!.userMessage,
          'You can leave a league only before its draft starts.',
        );
        expect(session.stage, Stage.lobby);
      },
    );

    test('a person with two leagues opens the one joined last', () async {
      final session = open(
        who: const Account(uid: 'anonymous-1', anonymous: false),
      );
      formLeague();
      source.docs['users/anonymous-1'] = {
        'leagues': {
          'fisher-hall': {'role': 'member', 'team_id': 'team-3'},
          'porch': {
            'role': 'owner',
            'team_id': 'team-1',
            'joined_at': DateTime.utc(2026, 12, 30),
          },
        },
      };
      await session.begin();
      await pumpEventQueue();
      expect(session.leagueId, 'porch');
      expect(session.stage, Stage.lobby);
    });
  });

  group('events go to the API, as the person who made them', () {
    late List<http.Request> sent;
    late http.Response Function(http.Request) reply;
    String? signedIn;

    var clock = DateTime.utc(2026, 12, 30, 12);

    ApiTracker tracker0({File? store, Duration? every}) {
      sent = [];
      clock = DateTime.utc(2026, 12, 30, 12);
      reply = (_) => http.Response('{"stored":1,"duplicates":0}', 202);
      signedIn = 'a';
      final tracker = ApiTracker(
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: ({bool fresh = false}) async => 'never-used',
          client: MockClient((request) async {
            sent.add(request);
            return reply(request);
          }),
        ),
        // The token names who is signed in now.
        token: () async => signedIn == null ? null : 'token-of-$signedIn',
        device: const DeviceInfo(
          osVersion: '27.2',
          model: 'iPhone16,1',
          appVersion: '0.1.0',
          appBuild: '1',
        ),
        every: every,
        store: store,
        now: () => clock,
      );
      addTearDown(tracker.dispose);
      return tracker;
    }

    List<Map<String, dynamic>> events(http.Request request) => [
      for (final event
          in (jsonDecode(request.body) as Map<String, dynamic>)['events']
              as List<dynamic>)
        event as Map<String, dynamic>,
    ];

    test(
      'one batch to POST /events, in the shape that the API takes',
      () async {
        final tracker = tracker0()..identify('a');
        tracker
          ..track(
            'client.lineup.saved',
            leagueId: 'porch',
            week: 2,
            properties: {'changed_slots': 2},
          )
          ..track('client.page.viewed', properties: {'page': 'cities'});
        await tracker.flush();
        expect(sent.single.method, 'POST');
        expect(sent.single.url.path, '/events');
        expect(sent.single.headers['Authorization'], 'Bearer token-of-a');
        final batch = events(sent.single);
        expect(batch, hasLength(2));
        expect(batch.first.keys.toSet(), {
          'event_id',
          'event',
          'session_id',
          'seq',
          'client_ts',
          'league_id',
          'week',
          'platform',
          'app_version',
          'app_build',
          'os_version',
          'device_model',
          'properties',
        });
        expect(
          batch.first['event_id'],
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        // The properties are the event's own, and nothing else.
        expect(batch.first['properties'], {'changed_slots': 2});
        // The stamp of every event, beside its name: its place in the
        // session, the phone's own time, and what the phone is.
        expect(batch.first['seq'], 1);
        expect(batch.first['client_ts'], clock.millisecondsSinceEpoch);
        expect(batch.first['app_version'], '0.1.0');
        expect(batch.first['app_build'], '1');
        expect(batch.first['os_version'], '27.2');
        expect(batch.first['device_model'], 'iPhone16,1');
        expect(batch.last['seq'], 2);
        // Optional fields are left out, never sent as null. No user id: the
        // server names the person from the token.
        expect(batch.last.containsKey('league_id'), isFalse);
        expect(batch.last.containsKey('week'), isFalse);
        expect(batch.last.containsKey('user_id'), isFalse);
        expect(tracker.waiting, 0);
        expect(
          uuidV7(
            null,
            DateTime.utc(2026),
          ).compareTo(uuidV7(null, DateTime.utc(2027))),
          lessThan(0),
        );
      },
    );

    test('an event carries its context, from one place', () async {
      final tracker = tracker0()
        ..context = (() => {
          'screen': 'week+city',
          'league_id': 'porch',
          'week': 3,
          'past': false,
          'account': 'google',
          'looking': false,
          // Not a field of the contract: it stays a property.
          'extra': 'kept',
        })
        ..identify('a')
        ..track('client.ui.tapped', properties: {'control': 'city.back'})
        // What a caller names itself wins over the context.
        ..track('client.lineup.saved', leagueId: 'other', week: 4);
      await tracker.flush();
      final batch = events(sent.single);
      for (final event in batch) {
        expect(event['platform'], 'ios');
        expect(event['app_version'], '0.1.0');
        for (final key in [
          'seq',
          'client_ts',
          'screen',
          'app_build',
          'account',
          'looking',
          'past',
          'os_version',
          'device_model',
        ]) {
          expect(event.containsKey(key), isTrue, reason: key);
        }
        expect(event['screen'], 'week+city');
        expect(event['account'], 'google');
        expect((event['properties'] as Map)['extra'], 'kept');
      }
      expect(batch.first['properties'], {
        'extra': 'kept',
        'control': 'city.back',
      });
      // Every call to the API names the session and the build.
      expect(tracker.headers(), {
        'X-Session-Id': batch.first['session_id'],
        'X-Platform': 'ios',
        'X-App-Version': '0.1.0',
        'X-App-Build': '1',
      });
      expect(batch.first['league_id'], 'porch');
      expect(batch.first['week'], 3);
      expect(batch.last['league_id'], 'other');
      expect(batch.last['week'], 4);
      // The count rises by one, so a gap says that an event was lost.
      expect([for (final event in batch) event['seq']], [1, 2]);
    });

    test('a packet of the native globe reaches the batch unchanged', () async {
      // As GlobeController.onTelemetry gives it: a name and flat values.
      const packet = <String, Object>{
        'kind': 'pinch',
        'target': 'empty',
        'duration_ms': 412,
        'fingers': 2,
        'start_zoom': 1.25,
        'end_zoom': 2.5,
        'start_lat': 41.5,
        'start_lon': -93.25,
        'cancelled': false,
        'rubber_band': true,
        'city_id': 'buffalo',
      };
      final tracker = tracker0()
        ..context = (() => {'screen': 'week', 'league_id': 'porch', 'week': 3})
        ..identify('a')
        ..track('client.globe.gesture', properties: packet)
        ..track(
          'client.globe.gpu_reset',
          properties: const {'reason': 'command_error', 'gpu_code': -4},
        );
      await tracker.flush();
      final batch = events(sent.single);
      expect(batch.first['event'], 'client.globe.gesture');
      expect(batch.first['properties'], packet);
      // With the same stamp as a tap: where the person was, and in order.
      expect(batch.first['screen'], 'week');
      expect(batch.first['league_id'], 'porch');
      expect(batch.first['seq'], 1);
      expect(batch.last['event'], 'client.globe.gpu_reset');
      expect(batch.last['properties'], {
        'reason': 'command_error',
        'gpu_code': -4,
      });
    });

    test(
      'a refused batch never costs a native event one of its fields',
      () async {
        // The globe's largest packet: 27 fields. An injected refusal of the
        // batch must change nothing in it, in that send or in any later one.
        final packet = <String, Object>{
          for (var i = 0; i < 27; i++) 'field_$i': i.isEven ? i : 'v$i',
        };
        final tracker = tracker0()
          ..context = (() => {
            'screen': 'week',
            'league_id': 'porch',
            'week': 3,
          })
          ..identify('a')
          ..track('client.globe.gesture', properties: packet)
          ..track('client.ui.tapped', properties: {'control': 'tab.week'});
        var refusals = 1;
        reply = (request) => refusals-- > 0
            ? http.Response(
                '{"code":"request/invalid","userMessage":"x","ref":"R-2"}',
                400,
              )
            : http.Response('{"stored":1,"duplicates":0}', 202);
        await tracker.flush();
        await tracker.flush();
        final all = [for (final request in sent) ...events(request)];
        final gestures = [
          for (final event in all)
            if (event['event'] == 'client.globe.gesture') event,
        ];
        // In the refused send and in the next one: all 27, and the stamp in
        // its own places beside them.
        expect(gestures.length, greaterThanOrEqualTo(2));
        for (final gesture in gestures) {
          expect(gesture['properties'], packet);
          expect(gesture['seq'], 1);
          expect(gesture['screen'], 'week');
        }
        expect(tracker.waiting, 0);
        // Later events too: nothing sticks after a refusal.
        sent.clear();
        tracker.track('client.globe.gesture', properties: packet);
        await tracker.flush();
        expect(events(sent.single).single['properties'], packet);
        expect(
          all.where((event) => event['event'] == 'client.telemetry.dropped'),
          isEmpty,
        );
      },
    );

    test('more than 30 fields: the rest are cut, and counted', () async {
      final tracker = tracker0()
        ..identify('a')
        ..track(
          'client.globe.gesture',
          properties: {for (var i = 0; i < 34; i++) 'field_$i': i},
        );
      await tracker.flush();
      await tracker.flush();
      final all = [for (final request in sent) ...events(request)];
      expect((all.first['properties'] as Map).length, ApiTracker.keys);
      final dropped = all.singleWhere(
        (event) => event['event'] == 'client.telemetry.dropped',
      );
      expect(dropped['properties'], {'count': 4, 'reason': 'fields_cut'});
    });

    test('an event from before the account waits, and goes as it', () async {
      final tracker = tracker0()
        ..track('client.page.viewed', properties: {'page': 'stalled'});
      expect(tracker.waiting, 1);
      await tracker.flush();
      expect(sent, isEmpty);
      tracker.identify('a');
      await tracker.flush();
      expect(sent.single.headers['Authorization'], 'Bearer token-of-a');
      expect(events(sent.single).single['event'], 'client.page.viewed');
    });

    test('what waits lives on the disk across a kill', () async {
      final folder = Directory.systemTemp.createTempSync('events');
      addTearDown(() => folder.deleteSync(recursive: true));
      final store = File('${folder.path}/events-waiting.json');
      final first = tracker0(store: store);
      reply = (_) => http.Response('{"code":"server/internal"}', 500);
      first
        ..identify('a')
        ..track('client.ui.tapped', properties: {'control': 'tab.week'});
      await first.hidden();
      expect(first.waiting, 2);
      first.dispose();
      // The app starts again: the same events go out, with the same ids.
      final ids = [for (final e in events(sent.last)) e['event_id']];
      final second = tracker0(store: store);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(second.waiting, 2);
      second.identify('a');
      await second.flush();
      expect([for (final e in events(sent.single)) e['event_id']], ids);
      expect(second.waiting, 0);
      // Another person on this phone gets none of them, and a count.
      await second.save();
      await first.save();
      final third = tracker0(store: store);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      signedIn = 'b';
      third.identify('b');
      await third.flush();
      final got = events(sent.single).single;
      expect(got['event'], 'client.telemetry.dropped');
      expect((got['properties'] as Map)['count'], 2);
      expect((got['properties'] as Map)['reason'], 'other_account');
    });

    test(
      'each event is on the disk at once, and the drop counts too',
      () async {
        final folder = Directory.systemTemp.createTempSync('events');
        addTearDown(() => folder.deleteSync(recursive: true));
        final store = File('${folder.path}/events-waiting.json');
        final first = tracker0(store: store)
          ..identify('a')
          ..identify('b')
          ..track('client.ui.tapped', properties: {'control': 'tab.week'});
        // No timer and no background: a crash now would find it on the disk.
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final kept =
            jsonDecode(store.readAsStringSync()) as Map<String, dynamic>;
        expect(kept['events'], hasLength(1));
        first.dispose();
        // A count of dropped events lives across the kill as well.
        store.writeAsStringSync(
          jsonEncode({
            'events': kept['events'],
            'lost': {'queue_full': 3},
          }),
        );
        final second = tracker0(store: store);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        signedIn = 'b';
        second.identify('b');
        await second.flush();
        final all = events(sent.single);
        expect(all.first['event'], 'client.ui.tapped');
        expect(all.last['event'], 'client.telemetry.dropped');
        expect((all.last['properties'] as Map)['count'], 3);
      },
    );

    test('one bad event in a batch: only that one is dropped', () async {
      final tracker = tracker0()..identify('a');
      for (var i = 0; i < 5; i++) {
        tracker.track('client.ui.tapped', properties: {'control': 'a.b$i'});
      }
      // The server refuses any batch that has the third event in it.
      final stored = <String>[];
      reply = (request) {
        final batch = events(request);
        if (batch.any((e) => (e['properties'] as Map)['control'] == 'a.b2')) {
          return http.Response(
            '{"code":"request/invalid","userMessage":"x","ref":"R-2"}',
            400,
          );
        }
        stored.addAll([
          for (final e in batch) '${(e['properties'] as Map)['control']}',
        ]);
        return http.Response('{"stored":1,"duplicates":0}', 202);
      };
      await tracker.flush();
      await tracker.flush();
      expect(stored.take(4), ['a.b0', 'a.b1', 'a.b3', 'a.b4']);
      expect(tracker.waiting, 0);
    });

    test('the queue keeps 1,000, and counts what it drops', () async {
      final tracker = tracker0()..identify('a');
      reply = (_) => http.Response('{"code":"server/internal"}', 500);
      for (var i = 0; i < ApiTracker.most + 7; i++) {
        tracker.track('client.ui.tapped', properties: {'control': 'a.b'});
      }
      await tracker.flush();
      expect(tracker.waiting, ApiTracker.most + 1);
      sent.clear();
      reply = (_) => http.Response('{"stored":1,"duplicates":0}', 202);
      await tracker.flush();
      final all = [for (final request in sent) ...events(request)];
      final dropped = all.singleWhere(
        (event) => event['event'] == 'client.telemetry.dropped',
      );
      expect((dropped['properties'] as Map)['count'], 7);
      expect((dropped['properties'] as Map)['reason'], 'queue_full');
    });

    test('the timer sends only when something waits', () async {
      const every = Duration(milliseconds: 60);
      Future<void> wait(int ms) =>
          Future<void>.delayed(Duration(milliseconds: ms));
      final tracker = tracker0(every: every)..identify('a');
      await wait(150);
      expect(sent, isEmpty);
      tracker.track('client.ui.tapped', properties: {'control': 'a.b'});
      await wait(20);
      expect(sent, isEmpty);
      await wait(120);
      expect(sent, hasLength(1));
      // Never an empty batch.
      await wait(200);
      expect(sent, hasLength(1));
    });

    test('away and back: one event each, a new session after 30 min', () async {
      final tracker = tracker0()
        ..identify('a')
        ..shown(cold: true, reduceMotion: false);
      clock = clock.add(const Duration(seconds: 90));
      await tracker.hidden();
      clock = clock.add(const Duration(minutes: 5));
      tracker.shown();
      clock = clock.add(const Duration(seconds: 1));
      await tracker.hidden();
      clock = clock.add(const Duration(minutes: 31));
      tracker.shown();
      await tracker.flush();
      final all = [for (final request in sent) ...events(request)];
      expect(
        [for (final event in all) event['event']],
        [
          'client.app.foregrounded',
          'client.app.backgrounded',
          'client.app.foregrounded',
          'client.app.backgrounded',
          'client.app.foregrounded',
        ],
      );
      expect((all[1]['properties'] as Map)['foreground_ms'], 90000);
      expect((all[2]['properties'] as Map)['away_ms'], 300000);
      expect(all[2]['session_id'], all[0]['session_id']);
      expect(all[4]['session_id'], isNot(all[0]['session_id']));
      expect(all[4]['seq'], 1);
    });

    test('a failure that repeats is counted, not sent each time', () async {
      final tracker = tracker0()..identify('a');
      const failure = ApiFailure(
        code: 'server/internal',
        userMessage: 'x',
        ref: 'R-1',
        status: 500,
        route: 'GET /x',
      );
      for (var i = 0; i < 25; i++) {
        tracker.apiFailed(failure);
      }
      expect(tracker.waiting, ApiTracker.sameFailures);
      clock = clock.add(const Duration(minutes: 2));
      tracker.apiFailed(failure);
      await tracker.flush();
      final all = [for (final request in sent) ...events(request)];
      expect(all, hasLength(ApiTracker.sameFailures + 2));
      expect(
        (all[ApiTracker.sameFailures]['properties'] as Map)['repeated'],
        15,
      );
    });

    test('the native side answers, or the defaults stand', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('fantasy_weather/device');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      // No native side yet (iOS today): the defaults, and no failure.
      final none = await DeviceInfo.read();
      expect(none.version, isNull);
      // Before the answer the platform is the one that the app was built
      // for, never another: Android is not "ios" for its first events.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(DeviceInfo.fallback().platform, 'android');
      expect((await DeviceInfo.read()).platform, 'android');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(DeviceInfo.fallback().platform, 'ios');
      expect((await DeviceInfo.read()).platform, 'ios');
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => {
          'platform': 'android',
          'os_version': '16',
          'device_model': 'Pixel 9',
          'app_version': '0.1.0',
          'app_build': 7,
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final device = await DeviceInfo.read();
      expect(device.platform, 'android');
      expect(device.version, '0.1.0+7');
      // The agreed channel gives the version with its build in it: the
      // build is not added a second time.
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => {
          'platform': 'android',
          'app_version': '0.1.0+1',
          'app_build': '1',
        },
      );
      expect((await DeviceInfo.read()).version, '0.1.0+1');
      expect(device.properties, {
        'os_version': '16',
        'device_model': 'Pixel 9',
        'app_build': '7',
      });
    });

    test('properties are flat and small, whatever a caller gives', () {
      final flat = ApiTracker.flat({
        'text': 'x' * 1500,
        'count': 3,
        'ratio': 0.5,
        'yes': true,
        'map': {'nested': 1},
        'list': [1, 2],
        'k' * 65: 'a key that is too long',
        for (var i = 0; i < 40; i++) 'extra$i': i,
      });
      expect((flat['text']! as String).length, 1000);
      expect(flat['count'], 3);
      expect(flat['ratio'], 0.5);
      expect(flat['yes'], true);
      expect(flat.containsKey('map'), isFalse);
      expect(flat.containsKey('list'), isFalse);
      expect(flat.keys.every((key) => key.length <= 64), isTrue);
      expect(flat.length, lessThanOrEqualTo(30));
      expect(
        flat.values.every((v) => v is String || v is num || v is bool),
        isTrue,
      );
    });

    test('at most 20 in a batch, and 20 that wait go at once', () async {
      final tracker = tracker0()..identify('a');
      for (var i = 0; i < 45; i++) {
        tracker.track('client.page.viewed', properties: {'page': 'p$i'});
      }
      await tracker.flush();
      expect([for (final request in sent) events(request).length], [20, 20, 5]);
    });

    test('a batch that fails waits and goes again with the same ids', () async {
      final tracker = tracker0()
        ..identify('a')
        ..track('client.page.viewed', properties: {'page': 'week'});
      reply = (_) => http.Response('{"code":"server/internal"}', 500);
      await tracker.flush();
      expect(tracker.waiting, 1);
      reply = (_) => http.Response('{"stored":1,"duplicates":0}', 202);
      await tracker.flush();
      expect(tracker.waiting, 0);
      expect(
        events(sent.last).single['event_id'],
        events(sent.first).single['event_id'],
      );
    });

    test('too many: the batch waits 60 s and goes again', () async {
      final tracker = tracker0()
        ..identify('a')
        ..track('client.page.viewed', properties: {'page': 'week'});
      reply = (_) => http.Response(
        '{"code":"events/too_many","userMessage":"x","ref":"R-22222222"}',
        429,
      );
      await tracker.flush();
      expect(tracker.waiting, 1);
      expect(sent, hasLength(1));
      // No loop: nothing goes before the pause is over.
      reply = (_) => http.Response('{"stored":1,"duplicates":0}', 202);
      clock = clock.add(const Duration(seconds: 59));
      await tracker.flush();
      expect(sent, hasLength(1));
      clock = clock.add(const Duration(seconds: 2));
      await tracker.flush();
      expect(tracker.waiting, 0);
      expect(
        events(sent.last).single['event_id'],
        events(sent.first).single['event_id'],
      );
    });

    test('a batch that the server will never take is counted', () async {
      final tracker = tracker0()
        ..identify('a')
        ..track('client.page.viewed', properties: {'page': 'week'});
      reply = (_) => http.Response(
        '{"code":"request/invalid","userMessage":"x","ref":"R-22222222"}',
        400,
      );
      await tracker.flush();
      expect(tracker.waiting, 0);
      // One try, in the one shape that the API takes: no second shape.
      expect(sent, hasLength(1));
      reply = (_) => http.Response('{"stored":1,"duplicates":0}', 202);
      await tracker.flush();
      final got = events(sent.last).single;
      expect(got['event'], 'client.telemetry.dropped');
      expect((got['properties'] as Map)['reason'], 'refused');
    });

    test(
      'an event from before a sign-out never goes out as the next person',
      () async {
        final tracker = tracker0()
          ..identify('a')
          ..track('client.city.opened', properties: {'from': 'list'});
        // Sign-out and the next login come before anything was sent.
        signedIn = 'b';
        tracker
          ..reset()
          ..identify('b');
        // The next person's own event goes out as them, with the count of
        // what was dropped and nothing of what it was.
        tracker.track('client.page.viewed', properties: {'page': 'week'});
        await tracker.flush();
        expect(sent.single.headers['Authorization'], 'Bearer token-of-b');
        expect(
          [for (final event in events(sent.single)) event['event']],
          ['client.page.viewed', 'client.telemetry.dropped'],
        );
      },
    );

    test(
      'the identity changes while a token is fetched: nothing is sent',
      () async {
        final tracker = tracker0()
          ..identify('a')
          ..track('client.city.opened', properties: {'from': 'list'});
        final sending = tracker.flush();
        // The login of another person lands in the middle of the send.
        signedIn = 'b';
        tracker.identify('b');
        await sending;
        expect(sent, isEmpty);
        expect(tracker.waiting, 0);
      },
    );

    test(
      'a sign-out sends what waits first, as the person who leaves',
      () async {
        final source = FakeSource()
          ..who = const Account(uid: 'seed-soren', anonymous: false);
        final sent = <http.Request>[];
        final api = ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((request) async {
            sent.add(request);
            return http.Response('{}', 202);
          }),
        );
        final tracker = ApiTracker(api: api, token: source.token, every: null);
        addTearDown(tracker.dispose);
        final session = Session(source: source, api: api, tracker: tracker);
        addTearDown(session.dispose);
        await session.begin();
        await session.signOut();
        final batches = [
          for (final request in sent)
            if (request.url.path == '/events') request,
        ];
        // signed_in and signed_out went out with the old person's token.
        expect(
          batches.first.headers['Authorization'],
          'Bearer token-of-seed-soren',
        );
        expect(
          [for (final e in events(batches.first)) e['event']],
          containsAllInOrder([
            'client.auth.signed_in',
            'client.auth.signed_out',
          ]),
        );
        // Nothing of the old person waits for the new one.
        await tracker.flush();
        for (final request in batches.skip(1)) {
          expect(
            request.headers['Authorization'],
            isNot('Bearer token-of-seed-soren'),
          );
          expect([
            for (final e in events(request)) e['event'],
          ], isNot(contains('client.auth.signed_out')));
        }
      },
    );
  });
}
