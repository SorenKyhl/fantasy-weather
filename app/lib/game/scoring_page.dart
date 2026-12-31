import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'game_controller.dart';
import 'model.dart';

/// How scoring works, in full: each rule with its rate, and beside it one
/// city of this league's own week as a sum that a person can check.
class ScoringPage extends StatelessWidget {
  const ScoringPage({super.key, required this.game, required this.padding});

  final GameController game;
  final EdgeInsets padding;

  /// "0.2" for a rate of 0.2.
  static String _rate(double per) {
    final text = per.toStringAsFixed(2);
    return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
  }

  static double _tenths(double inches) => (inches * _ten).round() / _ten;
  static const _ten = 10;

  /// The city of the week on screen that scored most in [metric], mine
  /// before theirs, with the sum of its points.
  static Widget? _example(League league, Metric metric) {
    RosterCity? best;
    for (final team in [league.home, league.away]) {
      for (final city in team.starters) {
        final scored = city.scored;
        if (city.slot.metric != metric ||
            scored?.points == null ||
            scored?.actual == null) {
          continue;
        }
        if (scored!.points! > (best?.scored?.points ?? 0)) best = city;
      }
      if (best != null) break;
    }
    final scored = best?.scored;
    final per = league.perPoint[metric];
    if (best == null || scored == null || per == null) return null;
    final unit = metric == Metric.temperature ? '°F' : ' in';
    final rate = ('1 point for each', '${_rate(per)}$unit');
    final normal = scored.normal;
    return WorkedExample(
      city: best.name,
      slot: best.slot,
      points: points(scored.points),
      steps: metric == Metric.temperature && normal != null
          ? [
              ('Mean of the week', amount(metric, scored.actual)),
              ('Normal for this week', amount(metric, normal)),
              (
                'From normal, warm or cold',
                amount(metric, (scored.actual! - normal).abs()),
              ),
              rate,
            ]
          : [
              (
                '${metric == Metric.rain ? 'Rain' : 'Snow'} this week',
                amount(metric, scored.actual),
              ),
              // The scorer counts whole tenths of an inch: say so where
              // that changes the sum.
              if (_tenths(scored.actual!) != scored.actual)
                (
                  'Counted in whole tenths',
                  '${_tenths(scored.actual!).toStringAsFixed(1)} in',
                ),
              rate,
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final league = game.shown ?? game.league!;
    Widget rule(Metric metric, String worth) => Padding(
      padding: const EdgeInsets.only(bottom: Space.s10),
      child: RuleCard(
        metric: metric,
        amount:
            '${_rate(league.perPoint[metric] ?? 0)}'
            '${metric == Metric.temperature ? '°F' : ' in'}',
        worth: worth,
      ),
    );
    return SubPage(
      title: 'How scoring works',
      onBack: game.back,
      padding: padding,
      children: [
        const InfoCard(
          title: 'You have 8 cities',
          body:
              'Each week 7 count and 1 sits out. Each city that counts has '
              'a place: 2 snow, 2 rain, 2 temp and 1 any weather. A city '
              'scores only the weather of its place.',
        ),
        const InfoCard(
          title: 'Real weather, Monday to Sunday',
          body:
              'Each of your 7 cities scores one weather type for the week. '
              'The numbers are NOAA’s official weather reports for each city.',
        ),
        rule(Metric.snow, 'of snow is 1 point'),
        ?_example(league, Metric.snow),
        rule(Metric.rain, 'of rain is 1 point'),
        ?_example(league, Metric.rain),
        rule(Metric.temperature, 'from normal is 1 point'),
        ?_example(league, Metric.temperature),
        const InfoCard(
          title: 'Temp counts both ways',
          body:
              'A week that is 6°F colder than normal scores the same as a '
              'week that is 6°F warmer. Normal is the usual mean for that '
              'week of the year in that city.',
        ),
        const InfoCard(
          title: 'Any weather',
          body:
              'This place takes the city’s best weather type of the week: '
              'rain, snow or temp.',
        ),
        InfoCard(
          title: 'Beat one team a week',
          body:
              'Your score is the sum of your 7 cities. The city that sits '
              'out scores nothing. The higher total wins the week. The '
              'season is ${league.weeks} weeks.',
        ),
        const InfoCard(
          title: 'No report, no points',
          body:
              'A day without a report is never counted as zero. A week '
              'that ended needs all 7 daily reports for rain and snow, and '
              '6 for temp.',
        ),
        const InfoCard(
          title: 'Projected',
          body:
              'What the week would score with the reports so far and, for '
              'the days still to come, the weather of the same week in '
              'earlier years. It is not a weather forecast.',
        ),
        InfoCard(
          title: 'Lineups lock',
          body:
              'Next week’s lineup locks ${deadlineLabel(league.deadline)}, '
              'Central time. After that the 7 cities and their places '
              'count as they are.',
        ),
      ],
    );
  }
}
