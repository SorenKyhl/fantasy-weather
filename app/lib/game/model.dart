import 'dart:math' as math;

/// The three weather measurements a lineup scores. Names match the globe
/// lane's `BarMetric` and the keys in the sample league.
enum Metric {
  rain('Rain'),
  snow('Snow'),
  temperature('Temp');

  const Metric(this.label);
  final String label;
}

enum Slot {
  rain('Rain'),
  snow('Snow'),
  temperature('Temp'),
  flex('Flex'),
  bench('Bench');

  const Slot(this.label);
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

class League {
  const League({
    required this.id,
    required this.name,
    required this.mark,
    required this.week,
    required this.weeks,
    required this.weekStart,
    required this.day,
    required this.live,
    required this.daysLeft,
    required this.marginError,
    required this.home,
    required this.away,
  });

  factory League.fromJson(Map<String, dynamic> json) {
    final league = json['league'] as Map<String, dynamic>;
    final matchup = json['matchup'] as Map<String, dynamic>;
    final teams = {
      for (final team in json['teams'] as List<dynamic>)
        (team as Map<String, dynamic>)['id'] as String: Team.fromJson(team),
    };
    return League(
      id: league['id'] as String,
      name: league['name'] as String,
      mark: league['mark'] as String,
      week: league['week'] as int,
      weeks: league['weeks'] as int,
      weekStart: DateTime.parse('${league['weekStart']}T00:00:00Z'),
      day: league['day'] as int,
      live: league['live'] as bool,
      daysLeft: matchup['daysLeft'] as int,
      marginError: (matchup['marginError'] as num).toDouble(),
      home: teams[matchup['home']]!,
      away: teams[matchup['away']]!,
    );
  }

  final String id, name, mark;
  final int week, weeks;
  final DateTime weekStart;

  /// The scoring day most starters have reported, 1 to 7.
  final int day;
  final bool live;
  final int daysLeft;

  /// Root mean square error of earlier weeks' projected margins, in points.
  final double marginError;

  /// [home] is the signed-in manager's team in this sample.
  final Team home, away;

  double get margin => home.score - away.score;

  /// The web game's live odds (public/demo.js winChance): a logistic curve on
  /// the expected margin, narrower as the week runs out.
  int get winChance {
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

  League withHome(Team next) => League(
    id: id,
    name: name,
    mark: mark,
    week: week,
    weeks: weeks,
    weekStart: weekStart,
    day: day,
    live: live,
    daysLeft: daysLeft,
    marginError: marginError,
    home: next,
    away: away,
  );
}
