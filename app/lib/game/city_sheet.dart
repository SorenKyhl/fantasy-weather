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
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grabber(),
          const SizedBox(height: 8),
          CityHead(
            city: city,
            owner: widget.mine ? null : league.away.name,
            score: scored?.points,
            onTag: () => setState(() => _explained = !_explained),
          ),
          const SizedBox(height: 8),
          // Room for the two lines of a place's explanation.
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.topLeft,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _explained ? explain(league, city.slot) : _why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.lead.tint(_explained ? Ink.soft : Ink.text),
                ),
              ),
            ),
          ),
          StatCells(metric: metric, weather: weather),
          const SizedBox(height: 22),
          DayBars(
            metric: metric,
            daily: weather?.daily ?? const [],
            normal: weather?.normal,
            today: league.day,
          ),
          if (finish != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.only(top: 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Ink.rule)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('The app’s guess', style: Txt.body.tint(Ink.soft)),
                  Text(points(finish), style: Txt.numRowWin),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
