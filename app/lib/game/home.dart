import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'model.dart';
import 'theme.dart';

const _pill = BorderRadius.all(Radius.circular(999));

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
      label: 'Weather type',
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
