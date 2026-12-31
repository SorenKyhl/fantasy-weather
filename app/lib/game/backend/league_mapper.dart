import 'dart:math' as math;

import '../model.dart';
import 'source.dart';

/// The documents of one league in one week, as the backend holds them
/// (backend/docs/data-model.md).
class LeagueDocs {
  const LeagueDocs({
    required this.id,
    required this.league,
    required this.teams,
    required this.myTeam,
    required this.week,
    required this.weekStart,
    required this.matchups,
    required this.lineups,
    required this.rosters,
    required this.cities,
    required this.readings,
    this.nextStart,
    this.standings,
    this.earlier = const [],
    this.upcoming,
    this.rates,
  });

  final String id;
  final Map<String, dynamic> league;
  final List<Doc> teams;

  /// The team the person plays, or looks at in the sample league.
  final String myTeam;

  /// The week to show, and its Monday as an ISO date.
  final int week;
  final String weekStart;

  /// The Monday of the week after the week in play: its lineup locks at
  /// noon Central that day.
  final String? nextStart;

  /// Of [week]: its games, and each team's eight cities with their places.
  final List<Doc> matchups, lineups;

  /// Each team's eight cities for the week after the week in play: the
  /// roster that the person can still change.
  final List<Doc> rosters;
  final Map<String, dynamic>? standings;

  /// Every city document, by id.
  final Map<String, Map<String, dynamic>> cities;

  /// The daily reports of the seven days of [week].
  final List<Map<String, dynamic>> readings;

  /// My team's games of the weeks before the week in play, oldest first.
  final List<Map<String, dynamic>> earlier;

  /// My team's game of the week after the week in play: it holds the
  /// server's projection for each place of next week's lineup.
  final Map<String, dynamic>? upcoming;

  /// `app_config/mobile.scoring_rates`. Without it, [backendRates].
  final Map<String, dynamic>? rates;
}

/// The scorer's rates (backend/src/scoring.ts RATES): the inches, or the
/// °F from normal, that make one point. Used only while the backend's own
/// (`app_config/mobile.scoring_rates`) have not arrived.
const backendRates = {
  Metric.rain: 0.1,
  Metric.snow: 0.2,
  Metric.temperature: 0.5,
};

const _normals = {
  Metric.rain: 'rain_in',
  Metric.snow: 'snow_in',
  Metric.temperature: 'temperature_f',
};

/// "rain_1" is the first rain place.
Slot slotOf(String key) => switch (key.split('_').first) {
  'rain' => Slot.rain,
  'snow' => Slot.snow,
  'temperature' => Slot.temperature,
  'flex' => Slot.flex,
  _ => Slot.bench,
};

/// The eight places of a lineup in the backend's names, in order.
const slotKeys = [
  'rain_1',
  'rain_2',
  'snow_1',
  'snow_2',
  'temperature_1',
  'temperature_2',
  'flex',
  'bench',
];

double? _number(Object? value) => (value as num?)?.toDouble();

/// The ISO week of an ISO date, 1 to 53.
int isoWeek(String date) {
  final day = DateTime.parse('${date}T00:00:00Z');
  final thursday = day.add(Duration(days: DateTime.thursday - day.weekday));
  final first = DateTime.utc(thursday.year);
  return 1 + thursday.difference(first).inDays ~/ 7;
}

String addDays(String date, int days) =>
    DateTime.parse('${date}T00:00:00Z')
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10);

/// One day's amount: inches, or the mean of the high and the low.
double? _daily(Metric metric, Map<String, dynamic>? reading) {
  if (reading == null) return null;
  switch (metric) {
    case Metric.rain:
      return _number(reading['precip_in']);
    case Metric.snow:
      return _number(reading['snow_in']);
    case Metric.temperature:
      final high = _number(reading['high_f']), low = _number(reading['low_f']);
      return high == null || low == null ? null : (high + low) / 2;
  }
}

double _round(double value, int decimals) {
  final unit = math.pow(10, decimals);
  return (value * unit).round() / unit;
}

/// Builds the league that the screens show from the backend's documents.
/// Points are the server's own, from the matchup. The weather of a city in
/// the types that it does not score in comes from the daily reports and the
/// normals, by the scorer's own sums. Nothing is projected: the backend has
/// no forecast and no odds.
League leagueFrom(LeagueDocs docs) {
  final league = docs.league;
  final current = league['current_week'] as int? ?? 0;
  final names = {for (final team in docs.teams) team.id: team.data['name']};
  String cityName(String id) => docs.cities[id]?['name'] as String? ?? id;

  // The reports of the week by city and by day of the week.
  final days = <String, List<Map<String, dynamic>?>>{};
  for (final reading in docs.readings) {
    final at = DateTime.parse('${reading['date']}T00:00:00Z')
        .difference(DateTime.parse('${docs.weekStart}T00:00:00Z'))
        .inDays;
    if (at < 0 || at > 6) continue;
    (days[reading['city_id'] as String] ??= List.filled(7, null))[at] = reading;
  }
  final normalAt = isoWeek(docs.weekStart) - 1;

  /// A city's week in one weather type, from its daily reports.
  Reading weather(String city, Metric metric) {
    // A city that cannot score a weather type has its days and no total.
    final eligible =
        (docs.cities[city]?['eligible']
            as Map<String, dynamic>?)?[metric.name] !=
        false;
    final daily = [
      for (final reading in days[city] ?? const <Map<String, dynamic>?>[])
        _daily(metric, reading),
    ];
    final reported = daily.whereType<double>().toList();
    final normals =
        (docs.cities[city]?['normals']
                as Map<String, dynamic>?)?[_normals[metric]]
            as List<dynamic>?;
    final normal = normals != null && normalAt < normals.length
        ? _number(normals[normalAt])
        : null;
    final sum = reported.fold(0.0, (a, b) => a + b);
    return Reading(
      actual: reported.isEmpty || !eligible
          ? null
          : switch (metric) {
              Metric.temperature => _round(sum / reported.length, 1),
              Metric.snow => _round(sum, 1),
              Metric.rain => _round(sum, 2),
            },
      normal: normal == null || !eligible ? null : _round(normal, 2),
      days: reported.length,
      daily: daily,
    );
  }

  Map<String, dynamic>? game(String team) {
    for (final matchup in docs.matchups) {
      if (matchup.data['home_team_id'] == team ||
          matchup.data['away_team_id'] == team) {
        return matchup.data;
      }
    }
    return null;
  }

  Team team(String id) {
    final lineup =
        docs.lineups.where((doc) => doc.id == id).firstOrNull?.data['slots']
            as Map<String, dynamic>? ??
        const {};
    final matchup = game(id);
    final scored = <String, Map<String, dynamic>>{
      for (final entry
          in (matchup?[matchup['home_team_id'] == id
                      ? 'home_slots'
                      : 'away_slots']
                  as List<dynamic>? ??
              const []))
        (entry as Map<String, dynamic>)['slot'] as String: entry,
    };
    return Team(
      id: id,
      name: names[id] as String? ?? id,
      cities: [
        for (final key in slotKeys)
          if (lineup[key] case final String city)
            () {
              final slot = slotOf(key);
              final entry = scored[key];
              final readings = {
                for (final metric in Metric.values)
                  Slot.values.byName(metric.name): weather(city, metric),
              };
              final winner = switch (entry?['winner']) {
                final String name => Metric.values.byName(name),
                _ => null,
              };
              if (entry != null) {
                final own =
                    readings[Slot.values.byName(
                      (slot.metric ?? winner ?? Metric.rain).name,
                    )]!;
                // The points and the amounts are the server's.
                readings[slot] = Reading(
                  actual: _number(entry['observed']) ?? own.actual,
                  normal: _number(entry['normal']) ?? own.normal,
                  points: _number(entry['points']),
                  // The server's own projection: nothing is worked out here.
                  projected: _number(entry['projected_points']),
                  expected: _number(entry['expected_points']),
                  days: entry['days_reported'] as int? ?? own.days,
                  daily: own.daily,
                  winner: winner,
                  reason: entry['reason'] as String?,
                );
              }
              return RosterCity(
                name: cityName(city),
                state: docs.cities[city]?['state'] as String? ?? '',
                slot: slot,
                readings: readings,
              );
            }(),
      ],
    );
  }

  final mine = game(docs.myTeam);
  final other = mine == null
      ? null
      : mine['home_team_id'] == docs.myTeam
      ? mine['away_team_id'] as String
      : mine['home_team_id'] as String;
  final home = team(docs.myTeam);
  final away = other == null
      ? const Team(id: '', name: '', cities: [])
      : team(other);
  // The scoring day that most starters have reported.
  final counts = <int, int>{};
  for (final city in [...home.starters, ...away.starters]) {
    final days = city.scored?.days ?? 0;
    counts[days] = (counts[days] ?? 0) + 1;
  }
  var day = 0;
  for (final entry in counts.entries) {
    final most = counts[day] ?? 0;
    if (entry.value > most || entry.value == most && entry.key > day) {
      day = entry.key;
    }
  }

  // My games of the weeks that ended.
  WeekResult result(Map<String, dynamic> past) {
    final atHome = past['home_team_id'] == docs.myTeam;
    return WeekResult(
      week: past['week'] as int,
      opponent:
          names[past[atHome ? 'away_team_id' : 'home_team_id']] as String? ??
          '',
      score: _number(past[atHome ? 'home_points' : 'away_points']) ?? 0,
      against: _number(past[atHome ? 'away_points' : 'home_points']) ?? 0,
    );
  }

  final rows = [
    for (final row in docs.standings?['rows'] as List<dynamic>? ?? const [])
      row as Map<String, dynamic>,
  ];
  LastWeek? last;
  final before = docs.earlier.where((m) => m['week'] == current - 1);
  if (before.firstOrNull case final past?) {
    final atHome = past['home_team_id'] == docs.myTeam;
    Map<String, dynamic>? best;
    for (final entry
        in past[atHome ? 'home_slots' : 'away_slots'] as List<dynamic>? ??
            const []) {
      final points = _number((entry as Map<String, dynamic>)['points']);
      if (points != null && points > (_number(best?['points']) ?? -1)) {
        best = entry;
      }
    }
    final won = result(past);
    final place = rows.indexWhere((row) => row['team_id'] == docs.myTeam);
    if (best != null) {
      last = LastWeek(
        week: won.week,
        opponent: won.opponent,
        score: won.score,
        against: won.against,
        bestCity: cityName(best['city_id'] as String),
        bestPoints: _number(best['points'])!,
        place: place + 1,
      );
    }
  }

  // Who holds each city of the pool next week.
  final holder = <String, String>{
    for (final roster in docs.rosters)
      for (final city
          in (roster.data['slots'] as Map<String, dynamic>? ?? const {}).values)
        city as String: roster.id,
  };
  final roster =
      docs.rosters
              .where((doc) => doc.id == docs.myTeam)
              .firstOrNull
              ?.data['slots']
          as Map<String, dynamic>?;
  final next = roster == null
      ? {for (final city in home.cities) city.name: city.slot}
      : {
          for (final key in slotKeys)
            if (roster[key] case final String city) cityName(city): slotOf(key),
        };
  // Next week's projection for each of my cities, in the place it holds.
  final ahead = <String, Outlook>{};
  final upcoming = docs.upcoming;
  if (upcoming != null) {
    final side = upcoming['home_team_id'] == docs.myTeam ? 'home' : 'away';
    for (final entry in upcoming['${side}_slots'] as List<dynamic>? ?? []) {
      final points = _number(
        (entry as Map<String, dynamic>)['projected_points'],
      );
      if (points != null) {
        ahead[entry['city_id'] as String] = Outlook(
          points: points,
          days: const [],
        );
      }
    }
    // The city that sits out, with the projection of its best weather.
    if (upcoming['${side}_bench'] case {
      'city_id': final String city,
      'projected_points': final num points,
    }) {
      ahead[city] = Outlook(points: points.toDouble(), days: const []);
    }
  }
  final chance = mine?['home_win_chance'] as int?;
  final start = docs.nextStart ?? addDays(docs.weekStart, 7);
  final name = league['name'] as String? ?? '';
  return League(
    id: docs.id,
    name: name,
    mark: name
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word[0].toUpperCase())
        .join(),
    week: docs.week,
    current: current,
    weeks: league['weeks_count'] as int? ?? 7,
    weekStart: DateTime.parse('${docs.weekStart}T00:00:00Z'),
    // Monday 12:00 in the league's own time (America/Chicago).
    deadline: DateTime.parse('${start}T12:00:00'),
    you: docs.myTeam,
    perPoint: {
      for (final metric in Metric.values)
        metric: switch (docs.rates?[metric.name]) {
          {'per': final num per, 'points': final num points} => per / points,
          _ => backendRates[metric]!,
        },
    },
    chance: chance == null
        ? null
        : mine!['home_team_id'] == docs.myTeam
        ? chance
        : 100 - chance,
    day: day,
    live: docs.week == current && mine?['status'] == 'live',
    daysLeft: 7 - day,
    marginError: _number(docs.standings?['margin_error']) ?? 0,
    home: home,
    away: away,
    results: [for (final past in docs.earlier) result(past)],
    table: [
      // Before the first week ends there is no table yet: every team
      // stands at 0–0, in the order of its seat.
      if (rows.isEmpty)
        for (final team
            in [...docs.teams]..sort(
              (a, b) => (a.data['seat'] as int? ?? 0).compareTo(
                b.data['seat'] as int? ?? 0,
              ),
            ))
          Standing(
            id: team.id,
            name: team.data['name'] as String? ?? '',
            won: 0,
            lost: 0,
            points: 0,
          ),
      for (final row in rows)
        Standing(
          id: row['team_id'] as String,
          name: names[row['team_id']] as String? ?? '',
          won: row['wins'] as int? ?? 0,
          lost: row['losses'] as int? ?? 0,
          tied: row['ties'] as int? ?? 0,
          points: _number(row['points_for']) ?? 0,
        ),
    ],
    games: [
      for (final matchup in docs.matchups)
        if (!identical(matchup.data, mine))
          [
            for (final side in ['home', 'away'])
              Side(
                names[matchup.data['${side}_team_id']] as String? ?? '',
                _number(matchup.data['${side}_points']) ?? 0,
              ),
          ],
    ],
    lastWeek: last,
    cities: {
      for (final id in league['city_ids'] as List<dynamic>? ?? const [])
        cityName(id as String): CityInfo(
          name: cityName(id),
          state: docs.cities[id]?['state'] as String? ?? '',
          owner: names[holder[id]] as String?,
          usualKind: Metric.rain,
          usual: null,
          // One entry: the weather of the place the city holds next week.
          next: switch (ahead[id]) {
            final outlook? => {
              next[cityName(id)]?.metric ?? Metric.rain: outlook,
            },
            null => const {},
          },
        ),
    },
    next: next,
  );
}
