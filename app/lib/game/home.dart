import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'model.dart';
import 'theme.dart';

const _pill = BorderRadius.all(Radius.circular(999));

/// "WEEK 4 · LIVE": the teal pill on both screens.
class WeekPill extends StatelessWidget {
  const WeekPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    height: 30,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: const BoxDecoration(color: Ink.tealWash, borderRadius: _pill),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox.square(
          dimension: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(color: Ink.mint, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          text.toUpperCase(),
          maxLines: 1,
          style: nunito(11, 14, weight: 900, color: Ink.mint, tracking: 0.08),
        ),
      ],
    ),
  );
}

class LeagueHeader extends StatelessWidget {
  const LeagueHeader(this.league, {super.key, this.onLongPressMark});

  final League league;

  /// The small debug entry: hold the league mark.
  final VoidCallback? onLongPressMark;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: onLongPressMark,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.teal,
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
              child: Text(
                league.mark,
                style: nunito(14, 18, weight: 900, color: Ink.bar),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Not a control yet, so the globe keeps the touches that land here.
        Expanded(
          child: IgnorePointer(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    league.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nunito(18, 22),
                  ),
                ),
                const SizedBox(width: 10),
                const GameIconView(GameIcon.chevronDown, color: Ink.dim),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ),
        IgnorePointer(
          child: WeekPill(
            'Week ${league.week} · ${league.live ? 'Live' : 'Final'}',
          ),
        ),
      ],
    ),
  );
}

/// The compact matchup: two names, two scores, the win bar and one status line.
class MatchupCard extends StatelessWidget {
  const MatchupCard(this.league, {super.key, this.onTap});

  final League league;
  final VoidCallback? onTap;

  /// The lead now, and the expected finals that set the odds: a team can be
  /// ahead today and still be the less likely winner.
  String get status {
    final margin = league.margin;
    final lead = margin.abs() < 0.05
        ? 'Tied'
        : '${margin > 0 ? 'Up' : 'Down'} ${margin.abs().toStringAsFixed(1)}';
    if (!league.live) return '$lead · Final';
    return '$lead · projected ${points(league.home.expected)}'
        '–${points(league.away.expected)}';
  }

  @override
  Widget build(BuildContext context) {
    final chance = league.winChance;
    Widget side(Team team, {required bool mine}) => Column(
      crossAxisAlignment: mine
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          team.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: nunito(12, 16, color: Ink.soft),
        ),
        const SizedBox(height: 2),
        Text(
          points(team.score),
          maxLines: 1,
          style: inter(
            30,
            32,
            weight: 900,
            tracking: -0.02,
            color: mine ? Ink.text : Ink.soft,
          ),
        ),
      ],
    );
    return Semantics(
      button: onTap != null,
      label:
          '${league.home.name} ${points(league.home.score)}, '
          '${league.away.name} ${points(league.away.score)}. '
          '$chance percent to win. $status',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: const BoxDecoration(
            color: Ink.card,
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: side(league.home, mine: true)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('vs', style: nunito(12, 16, color: Ink.dim)),
                  ),
                  Expanded(child: side(league.away, mine: false)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: _pill,
                child: SizedBox(
                  height: 6,
                  child: ColoredBox(
                    color: Ink.line,
                    child: FractionallySizedBox(
                      key: const ValueKey('win-bar'),
                      alignment: Alignment.centerLeft,
                      widthFactor: chance / 100,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Ink.teal,
                          borderRadius: _pill,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$chance% to win',
                    style: nunito(13, 16, color: Ink.mint),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        status,
                        maxLines: 1,
                        style: nunito(13, 16, weight: 700, color: Ink.soft),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rain / Snow / Temp: chooses what the globe's bars measure.
class MetricSwitch extends StatelessWidget {
  const MetricSwitch({
    super.key,
    required this.metric,
    required this.onChanged,
  });

  final Metric metric;
  final ValueChanged<Metric> onChanged;

  @override
  Widget build(BuildContext context) {
    final time = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
    );
    return Semantics(
      container: true,
      label: 'Bar metric',
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: const BoxDecoration(
          color: Ink.control,
          borderRadius: _pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in Metric.values)
              Semantics(
                button: true,
                selected: item == metric,
                label: item.label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(item),
                  // The drawn pill is 40 high as on the board. The target
                  // is the full 48 of the switch.
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      widthFactor: 1,
                      child: AnimatedContainer(
                        key: ValueKey('metric-${item.name}'),
                        duration: time,
                        curve: Curves.easeOut,
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: item == metric
                              ? Ink.metric(item)
                              : Ink.metric(item).withValues(alpha: 0),
                          borderRadius: _pill,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item == metric) ...[
                              GameIconView(switch (item) {
                                Metric.rain => GameIcon.drop,
                                Metric.snow => GameIcon.snowflake,
                                Metric.temperature => GameIcon.thermometer,
                              }, color: Ink.bar),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              item.label,
                              style: nunito(
                                14,
                                18,
                                weight: item == metric ? 900 : 800,
                                color: item == metric ? Ink.bar : Ink.soft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Solid = this week, outline = normal, in the metric's colour.
class BarLegend extends StatelessWidget {
  const BarLegend(this.metric, {super.key});

  final Metric metric;

  @override
  Widget build(BuildContext context) {
    const corner = BorderRadius.all(Radius.circular(3));
    Widget row(Decoration key, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(dimension: 10, child: DecoratedBox(decoration: key)),
        const SizedBox(width: 7),
        Text(text, style: nunito(12, 16)),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(
          BoxDecoration(color: Ink.metric(metric), borderRadius: corner),
          'This week',
        ),
        const SizedBox(height: 6),
        row(
          BoxDecoration(
            border: Border.all(color: Ink.text, width: 2),
            borderRadius: corner,
          ),
          'Normal',
        ),
      ],
    );
  }
}

/// A city's name and points, pinned beside its bar.
class CityLabel extends StatelessWidget {
  const CityLabel({
    super.key,
    required this.name,
    required this.value,
    this.mine = true,
    this.onTap,
  });

  final String name, value;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$name, $value points',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // The pill is 26 high. The padding makes the target 44.
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(color: Ink.pill, borderRadius: _pill),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, maxLines: 1, style: nunito(12, 16)),
              const SizedBox(width: 6),
              Text(
                value,
                maxLines: 1,
                // The opponent is a neutral, never coral.
                style: inter(12, 16, color: mine ? Ink.mint : Ink.text),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The starters that moved furthest from their projection in [metric]: the
/// only cities, with the selected one, that get a label on the globe.
List<RosterCity> topMovers(Team team, Metric metric, {int count = 2}) {
  double move(RosterCity city) {
    final reading = city.scored!;
    return ((reading.points ?? 0) - (reading.projected ?? 0)).abs();
  }

  final movers = [
    for (final city in team.starters)
      if (city.scored?.points != null && city.metricFor(metric) == metric) city,
  ]..sort((a, b) => move(b).compareTo(move(a)));
  return movers.take(count).toList();
}
