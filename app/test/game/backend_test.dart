import 'dart:convert';

import 'package:fantasy_weather/game/backend/api.dart';
import 'package:fantasy_weather/game/backend/backend_repository.dart';
import 'package:fantasy_weather/game/backend/league_mapper.dart';
import 'package:fantasy_weather/game/backend/source.dart';
import 'package:fantasy_weather/game/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

List<Doc> _docs(Object? list) => [
  for (final item in list! as List<dynamic>)
    (id: (item as Map<String, dynamic>)['id'] as String, data: item),
];

/// The seeded league of the backend's emulators, as the app reads it.
LeagueDocs fisherHall({String team = 'team-1', int week = 4}) {
  final all = backendFixture();
  final weeks = all['weeks'] as Map<String, dynamic>;
  final league = all['league'] as Map<String, dynamic>;
  final current = league['current_week'] as int;
  final shown = weeks['$week'] as Map<String, dynamic>;
  final start = shown['start_date'] as String;
  return LeagueDocs(
    id: 'fisher-hall',
    league: league,
    teams: _docs(all['teams']),
    myTeam: team,
    week: week,
    weekStart: start,
    nextStart:
        (weeks['${current + 1}'] as Map<String, dynamic>)['start_date']
            as String,
    matchups: _docs(shown['matchups']),
    lineups: _docs(shown['lineups']),
    rosters: _docs(
      (weeks['${current + 1}'] as Map<String, dynamic>)['lineups'],
    ),
    standings: all['standings'] as Map<String, dynamic>,
    cities: (all['cities'] as Map<String, dynamic>).cast(),
    readings: [
      for (final reading in all['readings'] as List<dynamic>)
        if (((reading as Map<String, dynamic>)['date'] as String).compareTo(
                  start,
                ) >=
                0 &&
            (reading['date'] as String).compareTo(addDays(start, 6)) <= 0)
          reading,
    ],
    rates:
        (all['config'] as Map<String, dynamic>)['scoring_rates']
            as Map<String, dynamic>,
    upcoming: [
      for (final matchup
          in (weeks['${current + 1}'] as Map<String, dynamic>)['matchups']
              as List<dynamic>)
        if ((matchup as Map<String, dynamic>)['home_team_id'] == team ||
            matchup['away_team_id'] == team)
          matchup,
    ].firstOrNull,
    earlier: [
      for (var n = 1; n < current; n++)
        for (final matchup
            in (weeks['$n'] as Map<String, dynamic>)['matchups']
                as List<dynamic>)
          if ((matchup as Map<String, dynamic>)['home_team_id'] == team ||
              matchup['away_team_id'] == team)
            matchup,
    ],
  );
}

void main() {
  test('the ISO week of a date', () {
    expect(isoWeek('2026-12-21'), 52);
    expect(isoWeek('2026-12-28'), 53);
    expect(isoWeek('2027-01-04'), 1);
    expect(isoWeek('2026-01-01'), 1);
    expect(addDays('2026-12-28', 7), '2027-01-04');
  });

  test('the seeded league is the bundled sample on Sunday night', () {
    final league = leagueFrom(fisherHall());
    final sample = sampleLeague();
    expect(league.name, sample.name);
    expect(league.mark, sample.mark);
    expect(league.week, 4);
    expect(league.past, isFalse);
    expect(league.live, isTrue);
    expect(league.day, sample.day);
    expect(league.home.name, sample.home.name);
    expect(league.away.name, sample.away.name);
    expect(league.home.score, closeTo(sample.home.score, 0.001));
    expect(league.away.score, closeTo(sample.away.score, 0.001));
    expect(league.deadline, sample.deadline);
    expect(league.perPoint, sample.perPoint);
    // City by city: the place, the points and the weather.
    for (final (mine, theirs) in [
      (league.home, sample.home),
      (league.away, sample.away),
    ]) {
      expect(
        [for (final city in mine.cities) (city.name, city.slot)],
        [for (final city in theirs.cities) (city.name, city.slot)],
      );
      for (final city in mine.cities) {
        final same = theirs.city(city.name)!;
        final what = '${city.name} ${city.slot.name}';
        expect(city.scored?.points, same.scored?.points, reason: what);
        expect(city.scored?.winner, same.scored?.winner, reason: what);
        for (final metric in Metric.values) {
          final a = city.weather(metric), b = same.weather(metric);
          expect(a?.actual, b?.actual, reason: '$what ${metric.name}');
          expect(a?.normal, b?.normal, reason: '$what ${metric.name} normal');
          expect(a?.daily, b?.daily, reason: '$what ${metric.name} days');
        }
      }
    }
    expect(
      [for (final row in league.rows) (row.$1.name, row.$2.name)],
      [for (final row in sample.rows) (row.$1.name, row.$2.name)],
    );
    // The table, the other games and the weeks that ended.
    // The seed's points for and the sample's differ by a little for four
    // teams (a note is with lane backend). The order and the records agree.
    expect(
      [for (final row in league.table) (row.name, row.record)],
      [for (final row in sample.table) (row.name, row.record)],
    );
    expect(league.table.first.points, 224.4);
    // The other three games, home side first. Two of the seed's scores
    // differ from the sample's (the same note).
    expect(
      {for (final game in league.games) '${game[0].name} v ${game[1].name}'},
      {
        'Jet Streamers v Cold Front Crew',
        'Polar Vortex v Heat Dome',
        'Fog Machine v Squall Line',
      },
    );
    expect(league.games, hasLength(3));
    // Week 1 differs by 0.2 a side in the seed (the same note).
    expect(
      [for (final r in league.results) (r.week, r.opponent, r.result)],
      [for (final r in sample.results) (r.week, r.opponent, r.result)],
    );
    expect(
      [for (final r in league.results.skip(1)) (r.score, r.against)],
      [for (final r in sample.results.skip(1)) (r.score, r.against)],
    );
    expect(league.lastWeek?.result, sample.lastWeek?.result);
    expect(league.lastWeek?.bestCity, sample.lastWeek?.bestCity);
    expect(league.lastWeek?.place, sample.lastWeek?.place);
    expect(league.next, sample.next);
    // Free: in the pool and on no roster of next week. Cheyenne has a
    // report station, so it is in the pool with the others.
    final free = {for (final city in league.free) city.name};
    expect(free, hasLength(8));
    expect(free, containsAll(['St. Louis', 'Tulsa', 'San Diego', 'Cheyenne']));
    expect(free.intersection(league.next.keys.toSet()), isEmpty);
    // The projection is the server's own, and equals the sample's.
    for (final city in league.home.starters) {
      final same = sample.home.city(city.name)!;
      expect(city.scored?.expected, same.scored?.expected, reason: city.name);
      expect(city.scored?.projected, same.scored?.projected, reason: city.name);
    }
    expect(league.projects, isTrue);
    expect(league.home.expected, closeTo(109.64, 0.01));
    expect(league.away.expected, closeTo(111.34, 0.01));
    // The server's odds, not the app's.
    expect(league.winChance, 41);
    expect(leagueFrom(fisherHall(team: 'team-5')).winChance, 59);
    // Next week's projection for each city, in the place it holds.
    expect(league.guess('New Orleans'), 7.67);
    // A bench city has the server's projection too.
    expect(league.guess('Miami'), 7.33);
  });

  test('before the first week ends every team stands at 0–0', () {
    final docs = fisherHall();
    final league = leagueFrom(
      LeagueDocs(
        id: docs.id,
        league: docs.league,
        teams: docs.teams,
        myTeam: docs.myTeam,
        week: docs.week,
        weekStart: docs.weekStart,
        matchups: docs.matchups,
        lineups: docs.lineups,
        rosters: docs.rosters,
        cities: docs.cities,
        readings: docs.readings,
        standings: const {'rows': <Object>[]},
      ),
    );
    expect(league.table, hasLength(8));
    expect(league.table.first.name, 'Lake Effect Mob');
    expect(league.table.every((row) => row.record == '0–0'), isTrue);
  });

  test('a week that ended shows as past', () {
    final league = leagueFrom(fisherHall(week: 3));
    expect(league.past, isTrue);
    expect(league.live, isFalse);
    expect(league.home.score, closeTo(51.0, 0.001));
    expect(league.away.name, 'Jet Streamers');
  });

  test('another person sees their own team first', () {
    final league = leagueFrom(fisherHall(team: 'team-5'));
    expect(league.home.name, 'Dew Point Dynasty');
    expect(league.away.name, 'Lake Effect Mob');
    expect(league.home.score, closeTo(104.6, 0.001));
  });

  group('the league on the backend', () {
    late FakeSource source;
    late List<http.Request> calls;
    http.Response Function(http.Request)? answer;

    BackendLeagueRepository open({String team = 'team-1'}) {
      source = FakeSource();
      calls = [];
      answer = null;
      final repository = BackendLeagueRepository(
        source: source,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((request) async {
            calls.add(request);
            return answer?.call(request) ?? http.Response('{}', 200);
          }),
        ),
        leagueId: 'fisher-hall',
        myTeam: team,
      );
      addTearDown(repository.dispose);
      return repository;
    }

    test('shows the week in play, and again when a score changes', () async {
      final repository = open();
      final seen = <League>[];
      final sub = repository.watch().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(seen.last.home.score, closeTo(106.9, 0.001));
      expect(seen.last.away.name, 'Dew Point Dynasty');
      // The score run writes the matchup: the screen follows.
      final game = source.docs['leagues/fisher-hall/weeks/4/matchups/m1']!;
      source.docs['leagues/fisher-hall/weeks/4/matchups/m1'] = {
        ...game,
        'home_slots': [
          for (final slot in game['home_slots'] as List<dynamic>)
            (slot as Map<String, dynamic>)['slot'] == 'rain_1'
                ? {...slot, 'points': 30}
                : slot,
        ],
      };
      source.changed();
      await pumpEventQueue();
      expect(seen.last.home.score, closeTo(109.9, 0.001));
    });

    test('a week that ended comes from its own documents', () async {
      final repository = open();
      final sub = repository.watch().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      final past = await repository.pastWeek(3);
      expect(past.past, isTrue);
      expect(past.home.score, closeTo(51.0, 0.001));
      expect(past.away.name, 'Jet Streamers');
    });

    test('an exchange saves next week’s lineup through the API', () async {
      final repository = open();
      final sub = repository.watch().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      // Miami sits out and Phoenix has a temp place.
      expect(await repository.exchange('Miami', 'Phoenix'), isTrue);
      expect(calls.single.method, 'PUT');
      expect(calls.single.url.path, '/leagues/fisher-hall/lineup');
      expect(
        calls.single.headers['Authorization'],
        'Bearer token-of-seed-soren',
      );
      final slots =
          (jsonDecode(calls.single.body) as Map<String, dynamic>)['slots']
              as Map<String, dynamic>;
      expect(slots.keys.toSet(), slotKeys.toSet());
      expect(slots['bench'], 'phoenix');
      expect(slots['temperature_2'], 'miami');
      expect(slots['rain_1'], 'new-orleans');
      // Undo puts the lineup from before back.
      await repository.undo();
      final back =
          (jsonDecode(calls.last.body) as Map<String, dynamic>)['slots']
              as Map<String, dynamic>;
      expect(back['bench'], 'miami');
      expect(back['temperature_2'], 'phoenix');
    });

    test('a city never takes a place it cannot score in', () async {
      final repository = open();
      final sub = repository.watch().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      // Miami cannot score snow.
      expect(await repository.exchange('Miami', 'Buffalo'), isFalse);
      expect(calls, isEmpty);
    });

    test('a swap and its undo', () async {
      final repository = open();
      final sub = repository.watch().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await repository.swapIn('Tulsa', 'Miami');
      expect(calls.single.url.path, '/leagues/fisher-hall/swaps');
      expect(jsonDecode(calls.single.body), {
        'drop_city_id': 'miami',
        'add_city_id': 'tulsa',
      });
      await repository.undo();
      expect(jsonDecode(calls.last.body), {
        'drop_city_id': 'tulsa',
        'add_city_id': 'miami',
        'undo': true,
      });
    });

    test(
      'a refusal carries the server’s code, sentence and reference',
      () async {
        final repository = open();
        final sub = repository.watch().listen((_) {});
        addTearDown(sub.cancel);
        await pumpEventQueue();
        answer = (_) => http.Response(
          '{"code":"lineup/locked","userMessage":"Week 5 is locked.",'
          '"ref":"R-7K2M9QXA"}',
          409,
        );
        await expectLater(
          repository.exchange('Miami', 'Phoenix'),
          throwsA(
            isA<ApiFailure>()
                .having((f) => f.code, 'code', 'lineup/locked')
                .having((f) => f.userMessage, 'sentence', 'Week 5 is locked.')
                .having((f) => f.ref, 'ref', 'R-7K2M9QXA')
                .having((f) => f.status, 'status', 409),
          ),
        );
      },
    );

    test('an expired token gets one new token and one more try', () async {
      final repository = open();
      final sub = repository.watch().listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      answer = (request) => request.headers['Authorization']!.endsWith('-fresh')
          ? http.Response('{}', 200)
          : http.Response(
              '{"code":"auth/invalid_token","userMessage":"Sign in again.",'
              '"ref":"R-22222222"}',
              401,
            );
      expect(await repository.exchange('Miami', 'Phoenix'), isTrue);
      expect(calls, hasLength(2));
    });

    test('a result seen is kept with the member, once', () async {
      source = FakeSource();
      calls = [];
      answer = null;
      final repository = BackendLeagueRepository(
        source: source,
        api: ApiClient(
          base: Uri.parse('http://api.test'),
          token: source.token,
          client: MockClient((request) async {
            calls.add(request);
            return http.Response('{}', 200);
          }),
        ),
        leagueId: 'fisher-hall',
        myTeam: 'team-1',
        uid: 'seed-soren',
      );
      addTearDown(repository.dispose);
      expect(await repository.seeResult(3), isTrue);
      expect(calls.single.url.path, '/leagues/fisher-hall/seen');
      expect(jsonDecode(calls.single.body), {'week': 3});
      // Another phone saw it: this phone marks nothing and plays nothing.
      source.docs['leagues/fisher-hall/members/seed-soren'] = {
        'last_seen_result_week': 3,
      };
      expect(await repository.seeResult(3), isFalse);
      expect(calls, hasLength(1));
    });

    test('no answer is a failure with a reference of the app’s own', () async {
      final api = ApiClient(
        base: Uri.parse('http://api.test'),
        token: ({bool fresh = false}) async => null,
        client: MockClient((_) => throw http.ClientException('offline')),
      );
      await expectLater(
        api.post('/leagues'),
        throwsA(
          isA<ApiFailure>()
              .having((f) => f.code, 'code', 'client/no_answer')
              .having((f) => f.ref, 'ref', matches(r'^C-[2-9A-HJ-NP-Z]{8}$')),
        ),
      );
    });
  });
}
