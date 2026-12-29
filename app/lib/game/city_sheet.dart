import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'model.dart';
import 'parts.dart';
import 'this_week.dart';
import 'theme.dart';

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
          _Head(
            city: city,
            owner: widget.mine ? null : league.away.name,
            points: scored?.points,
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
                  style: nunito(
                    17,
                    24,
                    color: _explained ? Ink.soft : Ink.text,
                  ),
                ),
              ),
            ),
          ),
          _Cells(metric: metric, weather: weather),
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
                  Text(
                    'The app’s guess',
                    style: nunito(15, 20, color: Ink.soft),
                  ),
                  Text(
                    points(finish),
                    style: inter(17, 22, weight: 900, tracking: -0.02),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({
    required this.city,
    required this.owner,
    required this.points,
    required this.onTag,
  });

  final RosterCity city;

  /// The other team's name, on their cities.
  final String? owner;
  final double? points;
  final VoidCallback onTag;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              city.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nunito(28, 32, weight: 900, tracking: -0.01),
            ),
            // The tag is 22 high. The padding makes the target 44.
            Semantics(
              button: true,
              label: city.slot.label,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTag,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 14, right: 24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SlotTag(city.slot, large: true),
                      if (owner != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '$owner’s city',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: nunito(13, 18, color: Ink.soft),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatPoints(points),
              style: inter(
                40,
                44,
                weight: 900,
                tracking: -0.03,
                // Teal is the manager's own team. The opponent is white.
                color: owner == null ? Ink.mint : Ink.text,
              ),
            ),
            const SizedBox(width: 5),
            Text('pts', style: nunito(14, 18, color: Ink.soft)),
          ],
        ),
      ),
    ],
  );
}

String formatPoints(double? value) => points(value);

/// This week, normal, and one against the other.
class _Cells extends StatelessWidget {
  const _Cells({required this.metric, required this.weather});

  final Metric metric;
  final Reading? weather;

  @override
  Widget build(BuildContext context) {
    final actual = weather?.actual, normal = weather?.normal;
    final (String, String) third;
    if (metric == Metric.temperature) {
      final off = actual == null || normal == null ? null : actual - normal;
      third = (
        off == null
            ? '—'
            : '${off < 0 ? '−' : '+'}${off.abs().toStringAsFixed(1)}°F',
        'vs normal',
      );
    } else {
      third = (
        actual == null || normal == null || normal <= 0
            ? '—'
            : (actual / normal).toStringAsFixed(1),
        '× normal',
      );
    }
    Widget cell(String value, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, maxLines: 1, style: inter(17, 22, tracking: -0.02)),
            const SizedBox(height: 2),
            Text(label, style: nunito(12, 16, weight: 700, color: Ink.soft)),
          ],
        ),
      ),
    );
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      child: Row(
        children: [
          cell(amount(metric, actual), 'This week'),
          cell(amount(metric, normal), 'Normal'),
          cell(third.$1, third.$2),
        ],
      ),
    );
  }
}

/// Monday to Sunday. A solid bar is a reported day, a flat line a reported
/// zero, a dashed outline a day without a report. Temperature days show how
/// far the day's mean was from the week's normal.
class DayBars extends StatelessWidget {
  const DayBars({
    super.key,
    required this.metric,
    required this.daily,
    required this.normal,
    required this.today,
  });

  final Metric metric;
  final List<double?> daily;
  final double? normal;
  final int today;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _tallest = 40.0;

  @override
  Widget build(BuildContext context) {
    final values = [
      for (var i = 0; i < 7; i++)
        switch (i < daily.length ? daily[i] : null) {
          null => null,
          final v when metric == Metric.temperature =>
            normal == null ? null : (v - normal!).abs(),
          final v => v,
        },
    ];
    final most = values.whereType<double>().fold(0.0, math.max);
    final color = Ink.metric(metric);
    return SizedBox(
      height: 62,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _bar(values[i], most, color),
                  const SizedBox(height: 6),
                  Text(
                    _letters[i],
                    style: nunito(
                      12,
                      16,
                      weight: i + 1 == today ? 900 : 800,
                      color: i + 1 == today
                          ? Ink.text
                          : (values[i] == null ? Ink.dim : Ink.soft),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bar(double? value, double most, Color color) {
    if (value == null) {
      return const SizedBox(
        height: 16,
        width: double.infinity,
        child: CustomPaint(painter: _Dashes()),
      );
    }
    final height = value <= 0 || most <= 0
        ? 3.0
        : math.max(3.0, _tallest * value / most);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: value <= 0 ? Ink.line : color,
        borderRadius: BorderRadius.all(
          Radius.circular(math.min(5, height / 2)),
        ),
      ),
    );
  }
}

class _Dashes extends CustomPainter {
  const _Dashes();

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          const Radius.circular(5),
        ),
      );
    final paint = Paint()
      ..color = Ink.dim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 6) {
        canvas.drawPath(metric.extractPath(at, at + 3.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => false;
}
