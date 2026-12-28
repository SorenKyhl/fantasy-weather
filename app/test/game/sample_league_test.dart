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
      expect(
        [for (final c in team.cities) c.slot.name],
        [
          'rain', 'rain', 'snow', 'snow', //
          'temperature', 'temperature', 'flex', 'bench',
        ],
      );
      expect(team.openSlots, isEmpty);
    }
  });

  test('weather values are the globe lane\'s own bar numbers', () {
    final bars = barSample()['cities'] as Map<String, dynamic>;
    final home = sampleLeague().home;
    for (final city in home.cities) {
      for (final metric in Metric.values) {
        final bar = bars[city.name][metric.name]['week'];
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
  });

  test('a daily report that is missing stays missing', () {
    final rain = sampleLeague().home.city('New Orleans')!.weather(Metric.rain)!;
    expect(rain.daily, [0, 2.65, 0.02, 0, 0, 0, null]);
    expect(rain.actual, 2.67);
    expect(rain.points, 27);
  });

  test('bench and start change the lineup and the score', () async {
    final repository = sampleRepository();
    final seen = <League>[];
    final watch = repository.watch().listen(seen.add);
    await pumpEventQueue();

    // A full lineup has no room for the bench city.
    expect(await repository.setStarting('Miami', starting: true), isFalse);

    expect(await repository.setStarting('Buffalo', starting: false), isTrue);
    await pumpEventQueue();
    expect(seen.last.home.city('Buffalo')!.slot, Slot.bench);
    expect(seen.last.home.score, closeTo(106.9 - 36.5, 0.001));
    expect(seen.last.home.openSlots, [Slot.snow]);

    // Miami has no snow comparison, so it cannot take the open snow slot.
    expect(await repository.setStarting('Miami', starting: true), isFalse);

    expect(await repository.setStarting('Buffalo', starting: true), isTrue);
    await pumpEventQueue();
    expect(seen.last.home.city('Buffalo')!.slot, Slot.snow);
    expect(seen.last.home.score, closeTo(106.9, 0.001));
    await watch.cancel();
    repository.dispose();
  });
}
