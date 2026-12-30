import 'package:flutter/widgets.dart';

import 'design/design.dart';
import 'format.dart';
import 'model.dart';

/// The content of the city card: what the city scored and why. Its height
/// without the bottom inset is [CitySheet.contentHeight]; the shell moves it.
class CitySheet extends StatefulWidget {
  const CitySheet({
    super.key,
    required this.league,
    required this.city,
    required this.mine,
    required this.metric,
  });

  /// Handle, head, the reason, three cells, days and the app's guess.
  static const contentHeight = 382.0;

  final League league;
  final RosterCity city;
  final bool mine;

  /// The weather this card is about.
  final Metric metric;

  @override
  State<CitySheet> createState() => _CitySheetState();
}

class _CitySheetState extends State<CitySheet> {
  bool _explained = false;

  @override
  void didUpdateWidget(CitySheet old) {
    super.didUpdateWidget(old);
    if (old.city.name != widget.city.name) _explained = false;
  }

  /// Why the city has these points, from the scorer's own rule.
  String get _why {
    final city = widget.city;
    if (!city.starting) return 'Sits out this week';
    final scored = city.scored;
    if (scored?.points == null) {
      return widget.league.day == 0
          ? 'No reports yet'
          : scored?.reason ?? 'No report';
    }
    final metric = widget.metric;
    final weather = city.weather(metric);
    final value = points(scored!.points);
    final actual = weather?.actual;
    if (actual == null) return '$value points.';
    if (metric == Metric.temperature) {
      final normal = weather?.normal;
      if (normal == null) return '$value points.';
      final off = actual - normal;
      if (off.abs() < 0.05) return 'At normal, so $value points.';
      return '${off.abs().toStringAsFixed(1)}°F '
          '${off > 0 ? 'warmer' : 'colder'} than normal, so $value points.';
    }
    final what = metric == Metric.rain ? 'rain' : 'snow';
    if (actual <= 0) return 'No $what, so $value points.';
    return '${amount(metric, actual)} of $what, so $value points.';
  }

  @override
  Widget build(BuildContext context) {
    final city = widget.city, league = widget.league, metric = widget.metric;
    final scored = city.scored;
    final weather = city.weather(metric);
    final finish = league.live && (scored?.days ?? 7) < 7
        ? scored?.expected
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sheet),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grabber(),
          const Gap.h(Space.s8),
          CityHead(
            city: city,
            owner: widget.mine ? null : league.away.name,
            score: scored?.points,
            onTag: () => setState(() => _explained = !_explained),
          ),
          const Gap.h(Space.s8),
          ReasonLine(
            _explained ? explain(league, city.slot) : _why,
            quiet: _explained,
          ),
          StatCells(metric: metric, weather: weather),
          // A week from the archive has totals and no days: no day bars.
          // The week in play has its seven days from Monday morning, each
          // an outline until its report comes.
          if (!league.past ||
              (weather?.daily ?? const []).any((day) => day != null)) ...[
            const Gap.h(Space.s24),
            DayBars(
              metric: metric,
              daily: weather?.daily ?? const [],
              normal: weather?.normal,
              // No day is "today" in a week that ended.
              today: league.past ? 0 : league.day,
            ),
          ],
          if (finish != null) ...[
            const Gap.h(Space.s20),
            ValueRow(label: 'The app’s guess', value: points(finish)),
          ],
        ],
      ),
    );
  }
}
