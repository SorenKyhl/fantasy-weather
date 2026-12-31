import 'package:fantasy_weather/game/model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('the sample holds two full teams with no shared city', () {
    final league = sampleLeague();
    expect(league.home.cities, hasLength(8));
    expect(league.away.cities, hasLength(8));
    final names = {
      for (final team in [league.home, league.away])
        for (final city in team.cities) city.name,
    };
    expect(names, hasLength(16));
    for (final team in [league.home, league.away]) {
      // The file lists rain first. The screens list snow first.
      expect([
        for (final c in team.cities) c.slot,
      ], unorderedEquals(lineupSlots));
    }
  });

  test('weather values are the globe lane\'s own bar numbers', () {
    final bars = barSample()['cities'] as Map<String, dynamic>;
    final home = sampleLeague().home;
    for (final city in home.cities) {
      for (final metric in Metric.values) {
        final weather =
            (bars[city.name] as Map<String, dynamic>)[metric.name]
                as Map<String, dynamic>;
        final bar = weather['week'] as Map<String, dynamic>?;
        final reading = city.weather(metric)!;
        if (bar == null) {
          expect(reading.points, isNull, reason: '${city.name} $metric');
          continue;
        }
        expect(reading.actual, closeTo(bar['actual'] as num, 0.005));
        expect(reading.normal, closeTo(bar['normal'] as num, 0.005));
        expect(reading.days, bar['days']);
      }
    }
  });

  test('scores count starters only and the odds follow the web formula', () {
    final league = sampleLeague();
    expect(league.home.score, closeTo(106.9, 0.001));
    expect(league.away.score, closeTo(104.6, 0.001));
    expect(league.home.city('Miami')!.scored, isNull);
    expect(league.winChance, 43);
    expect(league.week, 4);
    expect(league.day, 6);
    expect(league.daysLeft, 1);
    expect(league.margin, closeTo(2.3, 0.001));
  });

  test('a daily report that is missing stays missing', () {
    final rain = sampleLeague().home.city('New Orleans')!.weather(Metric.rain)!;
    expect(rain.daily, [0, 2.65, 0.02, 0, 0, 0, null]);
    expect(rain.actual, 2.67);
    expect(rain.points, 27);
  });

  test('the week has three moments with their own scores', () {
    final monday = sampleLeague(state: 'monday');
    expect(monday.day, 0);
    expect(monday.home.score, 0);
    expect(monday.margin, 0);
    expect(monday.barMetric, Metric.rain);
    // Monday lists the places in lineup order.
    expect(monday.rows.first.$1.name, 'New Orleans');

    final midweek = sampleLeague(state: 'midweek');
    expect(midweek.day, 3);
    expect(midweek.home.score, closeTo(81.4, 0.001));
    expect(midweek.barMetric, Metric.temperature);
    expect(midweek.rows.first.$1.name, 'Chicago');

    // The bars show the weather of my best city: Buffalo's snow.
    final sunday = sampleLeague();
    expect(sunday.barMetric, Metric.snow);
    expect(sunday.rows.first.$1.name, 'Buffalo');
    expect(sunday.rows.first.$2.name, 'Cleveland');

    final theirs = sampleLeague(you: 'dew-point-dynasty');
    expect(theirs.margin, closeTo(-2.3, 0.001));
  });

  test('each week that ended has its own opponent and result', () async {
    final league = sampleLeague();
    expect(league.current, 4);
    expect(league.past, isFalse);
    expect(
      [for (final r in league.results) '${r.week} ${r.result}'],
      ['1 Won', '2 Lost', '3 Won'],
    );
    final repository = sampleRepository();
    for (final result in league.results) {
      final week = await repository.pastWeek(result.week);
      expect(week.week, result.week);
      expect(week.past, isTrue);
      expect(week.live, isFalse);
      expect(week.away.name, result.opponent);
      expect(week.home.score, closeTo(result.score, 0.05));
      expect(week.away.score, closeTo(result.against, 0.05));
      expect(week.margin > 0, result.result == 'Won');
    }
    // Last week in League is the newest of them.
    expect(league.lastWeek!.score, league.results.last.score);
    repository.dispose();
  });

  test('the table and last week agree', () {
    final league = sampleLeague();
    expect(league.table, hasLength(8));
    final last = league.lastWeek!;
    expect(last.week, league.week - 1);
    for (final row in league.table) {
      expect(row.won + row.lost, last.week, reason: row.name);
    }
    final mine = league.table.indexWhere((row) => row.id == league.you);
    expect(mine + 1, last.place);
    expect(last.result, last.score > last.against ? 'Won' : 'Lost');
    expect(league.table[mine].won, greaterThanOrEqualTo(1));
    expect(league.games, hasLength(3));
    final others = {
      for (final g in league.games)
        for (final s in g) s.name,
    };
    expect(others, hasLength(6));
    expect(others, isNot(contains(league.home.name)));
    expect(others, isNot(contains(league.away.name)));
  });

  test('every city has one owner or none', () {
    final league = sampleLeague();
    expect(league.cities, hasLength(72));
    expect(league.free, hasLength(8));
    final owned = league.cities.values.where((c) => c.owner != null);
    expect(owned, hasLength(64));
    for (final city in league.home.cities) {
      expect(league.cities[city.name]!.owner, league.home.name);
    }
    // The free list has the forecast's best first.
    final guesses = [for (final c in league.free) c.guess(Slot.flex)!];
    expect(guesses, [...guesses]..sort((a, b) => b.compareTo(a)));
  });

  test('a hint names the size, the weather and the days', () {
    final league = sampleLeague();
    expect(league.hint('Buffalo')!.text, 'Big snow Tue');
    expect(league.guess('Buffalo'), 14.5);
    expect(league.hint('Seattle')!.text, 'Big rain Sat–Sun');
    expect(league.hint('Chicago')!.text, 'Big heat all week');
    final quiet = league.hint('New Orleans')!;
    expect(quiet.text, 'Nothing');
    expect(quiet.quiet, isTrue);
    // A city that cannot score snow has no guess and no hint there.
    expect(league.guess('Miami', Slot.snow), isNull);
    expect(league.hint('Miami', Slot.snow), isNull);
    // Heat or cold is the week's direction, not the peak day's: New Orleans
    // starts cold and ends the week warm.
    expect(
      league.hint('New Orleans', Slot.temperature)!.text,
      contains('heat'),
    );
    // Sitting out, a city shows its best weather.
    expect(league.guess('Miami'), league.guess('Miami', Slot.flex));
  });

  test(
    'next week changes by exchange, by swap and by the best lineup',
    () async {
      final repository = sampleRepository();
      final seen = <League>[];
      final watch = repository.watch().listen(seen.add);
      await pumpEventQueue();
      final start = seen.last.next;
      expect(seen.last.lineup.map((e) => e.$2), lineupSlots);

      // Miami cannot score snow, so it cannot take Denver's place.
      expect(await repository.exchange('Miami', 'Denver'), isFalse);
      await pumpEventQueue();
      expect(seen.last.next, start);

      expect(await repository.exchange('Miami', 'New Orleans'), isTrue);
      await pumpEventQueue();
      expect(seen.last.next['Miami'], Slot.rain);
      expect(seen.last.next['New Orleans'], Slot.bench);
      // This week's lineup is locked: its score does not move.
      expect(seen.last.home.score, closeTo(106.9, 0.001));

      await repository.undo();
      await pumpEventQueue();
      expect(seen.last.next, start);

      final best = seen.last.bestLineup!;
      await repository.setLineup(best);
      await pumpEventQueue();
      expect(seen.last.bestLineup, isNull);
      expect(seen.last.lineup.map((e) => e.$2), lineupSlots);

      // A free city goes at once to the place the best lineup gives it:
      // St. Louis is a temperature city, whatever place the dropped city
      // had.
      final before = seen.last.next;
      final free = seen.last.free.first.name;
      final out = seen.last.weakest;
      expect(free, 'St. Louis');
      expect(before[out], isNot(Slot.temperature));
      await repository.swapIn(free, out);
      await pumpEventQueue();
      expect(seen.last.next[free], Slot.temperature);
      expect(seen.last.bestLineup, isNull);
      expect(seen.last.lineup.map((e) => e.$2), lineupSlots);
      expect(seen.last.next.containsKey(out), isFalse);
      expect(seen.last.next, hasLength(8));
      expect(seen.last.free.map((c) => c.name), contains(out));
      expect(seen.last.free, hasLength(8));

      await repository.undo();
      await pumpEventQueue();
      expect(seen.last.next, before);
      expect(seen.last.next.containsKey(out), isTrue);

      // San Diego cannot score snow, so it does not take Buffalo's snow place.
      expect(seen.last.guess('San Diego', Slot.snow), isNull);
      await repository.swapIn('San Diego', 'Buffalo');
      await pumpEventQueue();
      final after = seen.last;
      expect(after.next.containsKey('San Diego'), isTrue);
      expect(after.lineup.map((e) => e.$2), lineupSlots);
      for (final (city, slot) in after.lineup) {
        if (slot.starts) {
          expect(after.guess(city, slot), isNotNull, reason: city);
        }
      }
      await watch.cancel();
      repository.dispose();
    },
  );

  test('another moment of the week keeps the next lineup', () async {
    final repository = sampleRepository();
    final seen = <League>[];
    final watch = repository.watch().listen(seen.add);
    await repository.exchange('Miami', 'New Orleans');
    repository.show('monday');
    await pumpEventQueue();
    expect(seen.last.day, 0);
    expect(seen.last.next['Miami'], Slot.rain);
    await watch.cancel();
    repository.dispose();
  });
}
