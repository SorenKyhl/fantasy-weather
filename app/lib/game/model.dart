import 'dart:math' as math;

/// The three weather measurements a lineup scores. Names match the globe
/// lane's `BarMetric` and the keys in the sample league.
enum Metric {
  rain('Rain'),
  snow('Snow'),
  temperature('Temp');

  const Metric(this.label);
  final String label;

  /// The order in which a screen lists the three: snow first.
  static const shown = [snow, rain, temperature];
}

enum Slot {
  rain('Rain'),
  snow('Snow'),
  temperature('Temp'),
  flex('Any weather'),
  bench('Sits out');

  const Slot(this.label);

  /// The place's name as a person reads it.
  final String label;

  bool get starts => this != bench;
  Metric? get metric => switch (this) {
    rain => Metric.rain,
    snow => Metric.snow,
    temperature => Metric.temperature,
    _ => null,
  };
}

/// One city's week in one slot, straight from the scorer. A null number means
/// "no report" or "no comparison" and is never shown as zero.
class Reading {
  const Reading({
    this.actual,
    this.normal,
    this.points,
    this.projected,
    this.expected,
    this.days = 0,
    this.daily = const [],
    this.winner,
    this.reason,
  });

  factory Reading.fromJson(Map<String, dynamic> json) => Reading(
    actual: (json['actual'] as num?)?.toDouble(),
    normal: (json['normal'] as num?)?.toDouble(),
    points: (json['points'] as num?)?.toDouble(),
    projected: (json['projected'] as num?)?.toDouble(),
    expected: (json['expected'] as num?)?.toDouble(),
    days: json['days'] as int? ?? 0,
    daily: [
      for (final value in json['daily'] as List<dynamic>? ?? const [])
        (value as num?)?.toDouble(),
    ],
    winner: json['winner'] == null
        ? null
        : Metric.values.byName(json['winner'] as String),
    reason: json['reason'] as String?,
  );

  /// Week to date in the metric's unit: inches, or the mean °F.
  final double? actual;
  final double? normal;
  final double? points;

  /// The projection made before the week: the mean of three prior years.
  final double? projected;

  /// The expected final points now that part of the week is reported.
  final double? expected;
  final int days;

  /// Monday to Sunday. Null where the station has not reported that day.
  final List<double?> daily;

  /// The category a flex slot scored.
  final Metric? winner;
  final String? reason;
}

class RosterCity {
  const RosterCity({
    required this.name,
    required this.state,
    required this.slot,
    required this.readings,
  });

  factory RosterCity.fromJson(Map<String, dynamic> json) => RosterCity(
    name: json['name'] as String,
    state: json['state'] as String,
    slot: Slot.values.byName(json['slot'] as String),
    readings: {
      for (final entry in (json['readings'] as Map<String, dynamic>).entries)
        Slot.values.byName(entry.key): Reading.fromJson(
          entry.value as Map<String, dynamic>,
        ),
    },
  );

  final String name, state;
  final Slot slot;

  /// A reading for every slot the city can fill, keyed rain, snow,
  /// temperature and flex.
  final Map<Slot, Reading> readings;

  bool get starting => slot.starts;

  /// What the city scores this week. Null on the bench.
  Reading? get scored => readings[slot];

  /// The reading a card shows: the slot's own, or for a bench city its flex
  /// value, which the web game also shows for comparison.
  Reading? get shown => scored ?? readings[Slot.flex];

  /// The weather the card and the globe show for this city: the slot's own
  /// metric, or the category its flex value scored.
  Metric metricFor(Metric fallback) =>
      slot.metric ?? readings[Slot.flex]?.winner ?? fallback;

  Reading? weather(Metric metric) => readings[Slot.values.byName(metric.name)];

  RosterCity withSlot(Slot next) =>
      RosterCity(name: name, state: state, slot: next, readings: readings);
}

class Team {
  const Team({required this.id, required this.name, required this.cities});

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    name: json['name'] as String,
    cities: [
      for (final city in json['cities'] as List<dynamic>)
        RosterCity.fromJson(city as Map<String, dynamic>),
    ],
  );

  final String id, name;
  final List<RosterCity> cities;

  Iterable<RosterCity> get starters => cities.where((c) => c.starting);

  /// Starters only. A slot without a report adds nothing, as in the web game.
  double get score => _sum((r) => r.points);
  double get expected => _sum((r) => r.expected);

  double _sum(double? Function(Reading) field) => starters.fold(
    0,
    (sum, city) => sum + (city.scored == null ? 0 : field(city.scored!) ?? 0),
  );

  RosterCity? city(String name) {
    for (final city in cities) {
      if (city.name == name) return city;
    }
    return null;
  }

  /// The slots of a full lineup that no starter holds.
  List<Slot> get openSlots {
    final open = [
      Slot.rain,
      Slot.rain,
      Slot.snow,
      Slot.snow,
      Slot.temperature,
      Slot.temperature,
      Slot.flex,
    ];
    for (final city in starters) {
      open.remove(city.slot);
    }
    return open;
  }

  Team withCity(RosterCity next) => Team(
    id: id,
    name: name,
    cities: [for (final city in cities) city.name == next.name ? next : city],
  );
}

/// What a city would score next week in one weather type if the bundled
/// forecast came true, and each day's share of it, Monday to Sunday.
class Outlook {
  const Outlook({required this.points, required this.days, this.swing});

  factory Outlook.fromJson(Map<String, dynamic> json) => Outlook(
    points: (json['points'] as num).toDouble(),
    days: [
      for (final v in json['days'] as List<dynamic>) (v as num).toDouble(),
    ],
    swing: json['swing'] == null
        ? null
        : [
            for (final v in json['swing'] as List<dynamic>)
              (v as num).toDouble(),
          ],
  );

  final double points;
  final List<double> days;

  /// Temperature only: each day's distance from normal in °F.
  final List<double>? swing;
}

/// One of the league's 72 cities, whoever holds it.
class CityInfo {
  const CityInfo({
    required this.name,
    required this.state,
    required this.owner,
    required this.usualKind,
    required this.usual,
    required this.next,
  });

  factory CityInfo.fromJson(Map<String, dynamic> json) {
    final usual = json['usual'] as Map<String, dynamic>;
    final next = json['next'] as Map<String, dynamic>;
    return CityInfo(
      name: json['name'] as String,
      state: json['state'] as String,
      owner: json['owner'] as String?,
      usualKind: Metric.values.byName(usual['kind'] as String),
      usual: (usual['points'] as num?)?.toDouble(),
      next: {
        for (final metric in Metric.values)
          if (next[metric.name] case final Map<String, dynamic> outlook)
            metric: Outlook.fromJson(outlook),
      },
    );
  }

  final String name, state;

  /// The team that holds the city this week. Null when it is free.
  final String? owner;

  /// The weather type the city usually scores most in, and those points for
  /// one week: the same weeks of the season in the three years before.
  final Metric usualKind;
  final double? usual;

  /// Next week by weather type. A type the city cannot score in is absent.
  final Map<Metric, Outlook> next;

  /// The weather type the forecast favours.
  Metric? get bestKind {
    Metric? best;
    for (final entry in next.entries) {
      if (best == null || entry.value.points > next[best]!.points) {
        best = entry.key;
      }
    }
    return best;
  }

  /// The app's guess for the city in [slot] next week. Null where the city
  /// cannot score.
  double? guess(Slot slot) => next[slot.metric ?? bestKind]?.points;
}

/// A short weather hint for next week: "Big snow Tue–Wed".
class Hint {
  const Hint(this.text, {this.quiet = false});

  final String text;

  /// Nothing worth a look.
  final bool quiet;

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// [big] is the score that the top quarter of city-weeks reach at this
  /// time of year (public/forecast-points.js pointLevels).
  static Hint? of(CityInfo city, Slot slot, double big) {
    final kind = slot.metric ?? city.bestKind;
    final outlook = city.next[kind];
    if (kind == null || outlook == null || outlook.days.length != 7) {
      return null;
    }
    if (outlook.points < 1) return const Hint('Nothing', quiet: true);
    var peak = 0;
    for (var i = 1; i < outlook.days.length; i++) {
      if (outlook.days[i] > outlook.days[peak]) peak = i;
    }
    // The run of days around the best one that add most of the points.
    final floor = outlook.days[peak] * 0.6;
    var from = peak, to = peak;
    while (from > 0 && outlook.days[from - 1] >= floor) {
      from--;
    }
    while (to < outlook.days.length - 1 && outlook.days[to + 1] >= floor) {
      to++;
    }
    final what = switch (kind) {
      Metric.rain => 'rain',
      Metric.snow => 'snow',
      // The week's own direction: a cold day in a warm week takes points
      // away, so the peak day alone can point the wrong way.
      Metric.temperature =>
        (outlook.swing ?? const []).fold(0.0, (sum, day) => sum + day) < 0
            ? 'cold'
            : 'heat',
    };
    final when = from == 0 && to == outlook.days.length - 1
        ? 'all week'
        : from == to
        ? _days[from]
        : '${_days[from]}–${_days[to]}';
    return Hint('${outlook.points >= big ? 'Big' : 'Small'} $what $when');
  }
}

class Standing {
  const Standing({
    required this.id,
    required this.name,
    required this.won,
    required this.lost,
    required this.points,
    this.tied = 0,
  });

  factory Standing.fromJson(Map<String, dynamic> json) => Standing(
    id: json['id'] as String,
    name: json['name'] as String,
    won: json['won'] as int,
    lost: json['lost'] as int,
    tied: json['tied'] as int? ?? 0,
    points: (json['points'] as num).toDouble(),
  );

  final String id, name;
  final int won, lost, tied;

  /// "2–1", or "2–1–1" with a tied game.
  String get record => tied == 0 ? '$won–$lost' : '$won–$lost–$tied';
  final double points;
}

/// One side of another game this week.
class Side {
  const Side(this.name, this.score);

  final String name;
  final double score;
}

/// The manager's game in a week that ended, as one line of the week menu.
class WeekResult {
  const WeekResult({
    required this.week,
    required this.opponent,
    required this.score,
    required this.against,
  });

  factory WeekResult.fromJson(Map<String, dynamic> json) => WeekResult(
    week: json['week'] as int,
    opponent: json['opponent'] as String,
    score: (json['score'] as num).toDouble(),
    against: (json['against'] as num).toDouble(),
  );

  final int week;
  final String opponent;
  final double score, against;

  /// "Won", "Lost" or "Tied".
  String get result {
    final margin = score - against;
    if (margin.abs() < 0.05) return 'Tied';
    return margin > 0 ? 'Won' : 'Lost';
  }
}

/// The manager's game in the week before this one.
class LastWeek {
  const LastWeek({
    required this.week,
    required this.opponent,
    required this.score,
    required this.against,
    required this.bestCity,
    required this.bestPoints,
    required this.place,
  });

  factory LastWeek.fromJson(Map<String, dynamic> json) {
    final best = json['best'] as Map<String, dynamic>;
    return LastWeek(
      week: json['week'] as int,
      opponent: json['opponent'] as String,
      score: (json['score'] as num).toDouble(),
      against: (json['against'] as num).toDouble(),
      bestCity: best['city'] as String,
      bestPoints: (best['points'] as num).toDouble(),
      place: json['place'] as int,
    );
  }

  final int week, place;
  final String opponent, bestCity;
  final double score, against, bestPoints;

  /// "Won", "Lost" or "Tied".
  String get result {
    final margin = score - against;
    if (margin.abs() < 0.05) return 'Tied';
    return margin > 0 ? 'Won' : 'Lost';
  }
}

/// The places of a lineup, in the order the screens list them.
const lineupSlots = [
  Slot.snow,
  Slot.snow,
  Slot.rain,
  Slot.rain,
  Slot.temperature,
  Slot.temperature,
  Slot.flex,
  Slot.bench,
];

class League {
  const League({
    required this.id,
    required this.name,
    required this.mark,
    required this.week,
    required this.weeks,
    required this.weekStart,
    required this.deadline,
    required this.day,
    required this.live,
    required this.daysLeft,
    required this.marginError,
    required this.home,
    required this.away,
    this.you = '',
    this.current,
    this.results = const [],
    this.big = 13,
    this.perPoint = const {},
    this.table = const [],
    this.games = const [],
    this.lastWeek,
    this.cities = const {},
    this.next = const {},
    this.chance,
  });

  /// [state] picks one of the bundled moments of the week: "monday",
  /// "midweek" or "sunday".
  factory League.fromJson(
    Map<String, dynamic> json, {
    String state = 'sunday',
  }) {
    final league = json['league'] as Map<String, dynamic>;
    final now =
        (json['states'] as Map<String, dynamic>)[state] as Map<String, dynamic>;
    final teams = [
      for (final team in now['teams'] as List<dynamic>)
        Team.fromJson(team as Map<String, dynamic>),
    ];
    final you = league['you'] as String;
    final home = teams.firstWhere((team) => team.id == you);
    return League(
      id: league['id'] as String,
      name: league['name'] as String,
      mark: league['mark'] as String,
      week: now['week'] as int? ?? league['week'] as int,
      current: league['week'] as int,
      results: [
        for (final row in json['results'] as List<dynamic>? ?? const [])
          WeekResult.fromJson(row as Map<String, dynamic>),
      ],
      weeks: league['weeks'] as int,
      weekStart: DateTime.parse('${league['weekStart']}T00:00:00Z'),
      deadline: DateTime.parse(league['deadline'] as String),
      you: you,
      big: ((league['forecastLevels'] as List<dynamic>).first as num)
          .toDouble(),
      perPoint: {
        for (final MapEntry(:key, value: Map<String, dynamic> rate)
            in (league['rates'] as Map<String, dynamic>).entries)
          Metric.values.byName(key):
              (rate['per'] as num) / (rate['points'] as num),
      },
      day: now['day'] as int,
      live: now['live'] as bool,
      daysLeft: now['daysLeft'] as int,
      marginError: (now['marginError'] as num).toDouble(),
      home: home,
      away: teams.firstWhere((team) => team.id != you),
      table: [
        for (final row in json['table'] as List<dynamic>)
          Standing.fromJson(row as Map<String, dynamic>),
      ],
      games: [
        for (final game in now['games'] as List<dynamic>)
          [
            for (final side in game as List<dynamic>)
              Side(
                (side as Map<String, dynamic>)['name'] as String,
                (side['score'] as num).toDouble(),
              ),
          ],
      ],
      // Week 1 has no week before it.
      lastWeek: switch (json['lastWeek']) {
        final Map<String, dynamic> last => LastWeek.fromJson(last),
        _ => null,
      },
      cities: {
        for (final city in json['cities'] as List<dynamic>)
          (city as Map<String, dynamic>)['name'] as String: CityInfo.fromJson(
            city,
          ),
      },
      // Next week starts from this week's lineup.
      next: {for (final city in home.cities) city.name: city.slot},
    );
  }

  final String id, name, mark;
  final int week, weeks;

  /// The week in play. [week] is before it when this is a week that ended.
  final int? current;
  bool get past => current != null && week < current!;

  /// The manager's games in the weeks that ended, oldest first.
  final List<WeekResult> results;
  final DateTime weekStart;

  /// When next week's lineup locks, in the league's own time.
  final DateTime deadline;

  /// The scoring day most starters have reported, 0 to 7.
  final int day;
  final bool live;
  final int daysLeft;

  /// Root mean square error of earlier weeks' projected margins, in points.
  final double marginError;

  /// [home] is the signed-in manager's team in this sample.
  final Team home, away;

  /// The manager's team id.
  final String you;

  /// A forecast score that counts as big at this time of year.
  final double big;

  /// The scorer's rate: the inches, or the °F from normal, that make one
  /// point.
  final Map<Metric, double> perPoint;

  /// The table after the weeks that ended, best first.
  final List<Standing> table;

  /// This week's other games.
  final List<List<Side>> games;
  final LastWeek? lastWeek;

  /// All the league's cities, by name.
  final Map<String, CityInfo> cities;

  /// Next week's lineup: the manager's eight cities and the place of each.
  final Map<String, Slot> next;

  double get margin => home.score - away.score;

  /// True when the league has an expected finish for the week in play. The
  /// bundled sample has one. The backend does not compute one yet.
  bool get projects =>
      live &&
      [
        ...home.starters,
        ...away.starters,
      ].any((city) => city.scored?.expected != null);

  /// The server's chance that the manager wins, in whole percent. Null in
  /// the bundled sample, which works it out itself.
  final int? chance;

  /// The chance that the manager wins: the server's own number, or for the
  /// bundled sample the web game's live odds (public/demo.js winChance), a
  /// logistic curve on the expected margin, narrower as the week runs out.
  int get winChance {
    if (this.chance case final served?) return served;
    final played = [
      ...home.starters,
      ...away.starters,
    ].fold(0, (most, city) => math.max(most, city.scored?.days ?? 0));
    final remaining = math.max(1 / 7, (7 - played) / 7);
    final scale = marginError * math.sqrt(3 * remaining) / math.pi;
    final chance =
        100 / (1 + math.exp(-(home.expected - away.expected) / scale));
    return chance.round().clamp(1, 99);
  }

  /// The weather the bars on This week show: that of my best city so far.
  /// Rain before the first report.
  Metric get barMetric {
    RosterCity? best;
    for (final city in home.starters) {
      if ((city.scored?.points ?? 0) > (best?.scored?.points ?? 0)) best = city;
    }
    return best?.metricFor(Metric.rain) ?? Metric.rain;
  }

  /// True when both cities of a row have a reported score, so the two can
  /// be compared one against the other.
  bool comparable((RosterCity, RosterCity) row) =>
      day > 0 && row.$1.scored?.points != null && row.$2.scored?.points != null;

  /// My starters beside theirs, place by place, my best first.
  List<(RosterCity, RosterCity)> get rows {
    final mine = home.starters.toList(), theirs = away.starters.toList();
    final pairs = [
      for (var i = 0; i < mine.length && i < theirs.length; i++)
        (mine[i], theirs[i]),
    ];
    if (day == 0) return pairs;
    return pairs..sort(
      (a, b) =>
          (b.$1.scored?.points ?? -1).compareTo(a.$1.scored?.points ?? -1),
    );
  }

  // ---- Next week ----------------------------------------------------------

  /// The next lineup in list order: the seven places, then who sits out.
  List<(String, Slot)> get lineup {
    final left = next.entries.toList();
    return [
      for (final slot in lineupSlots)
        if (left.indexWhere((e) => e.value == slot) case final at when at >= 0)
          (left.removeAt(at).key, slot),
    ];
  }

  double? guess(String city, [Slot? slot]) =>
      cities[city]?.guess(slot ?? next[city] ?? Slot.flex);

  Hint? hint(String city, [Slot? slot]) => switch (cities[city]) {
    final info? => Hint.of(info, slot ?? next[city] ?? Slot.flex, big),
    null => null,
  };

  double _total(Map<String, Slot> lineup) => lineup.entries.fold(
    0,
    (sum, e) => sum + (e.value.starts ? cities[e.key]?.guess(e.value) ?? 0 : 0),
  );

  /// The lineup with the highest guess, or null when the current one has it.
  Map<String, Slot>? get bestLineup {
    final names = next.keys.toList();
    var best = _total(next) + 0.05;
    Map<String, Slot>? found;
    final placed = <String, Slot>{};
    void place(int at, List<Slot> open, double sum) {
      if (at == names.length) {
        if (sum > best) {
          best = sum;
          found = Map.of(placed);
        }
        return;
      }
      for (final slot in open.toSet()) {
        final guess = slot.starts ? cities[names[at]]?.guess(slot) : 0.0;
        // A city never takes a place it cannot score in.
        if (guess == null) continue;
        placed[names[at]] = slot;
        place(at + 1, [...open]..remove(slot), sum + guess);
      }
    }

    place(0, lineupSlots, 0);
    return found;
  }

  /// The free cities, the forecast's best first.
  List<CityInfo> get free {
    final list = [
      for (final city in cities.values)
        if (!next.containsKey(city.name) &&
            (city.owner == null || city.owner == home.name))
          city,
    ];
    return list..sort(
      (a, b) => (b.guess(Slot.flex) ?? -1).compareTo(a.guess(Slot.flex) ?? -1),
    );
  }

  /// My city with the lowest guess where it stands: the first to swap out.
  String get weakest {
    var name = next.keys.first;
    for (final city in next.keys) {
      if ((guess(city) ?? -1) < (guess(name) ?? -1)) name = city;
    }
    return name;
  }

  League withNext(Map<String, Slot> lineup) => League(
    id: id,
    name: name,
    mark: mark,
    week: week,
    current: current,
    results: results,
    weeks: weeks,
    weekStart: weekStart,
    deadline: deadline,
    day: day,
    live: live,
    daysLeft: daysLeft,
    marginError: marginError,
    home: home,
    away: away,
    you: you,
    big: big,
    perPoint: perPoint,
    table: table,
    games: games,
    lastWeek: lastWeek,
    cities: cities,
    next: lineup,
  );
}

/// The starter with the most points: the one city of a team, with the
/// selected one, that gets a label on the globe. With a [filter] it is the
/// best of the cities whose place scores that weather. Null before the
/// first report.
RosterCity? topScorer(Team team, [Metric? filter]) {
  RosterCity? best;
  for (final city in team.starters) {
    final points = city.scored?.points;
    if (points == null || points <= 0) continue;
    if (filter != null && city.metricFor(filter) != filter) continue;
    if (points > (best?.scored?.points ?? 0)) best = city;
  }
  return best;
}
