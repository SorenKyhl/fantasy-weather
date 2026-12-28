import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'model.dart';
import 'theme.dart';

const _pill = BorderRadius.all(Radius.circular(999));

/// The content of the city card. Its height without the bottom inset is
/// [CitySheet.contentHeight]; the shell moves it.
class CitySheet extends StatelessWidget {
  const CitySheet({
    super.key,
    required this.city,
    required this.team,
    required this.mine,
    required this.metric,
    required this.day,
    this.notice,
    this.onStart,
    this.onBench,
  });

  /// Handle, header, stats, days and actions with the board's 14-point gaps.
  static const contentHeight = 302.0;

  final RosterCity city;
  final Team team;
  final bool mine;

  /// The weather this card is about.
  final Metric metric;

  /// The scoring day in progress, 1 to 7.
  final int day;
  final String? notice;
  final VoidCallback? onStart, onBench;

  @override
  Widget build(BuildContext context) {
    final scored = city.shown;
    final weather = city.weather(metric);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: SizedBox(
              width: 36,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Ink.line, borderRadius: _pill),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Header(
            city: city,
            team: team,
            mine: mine,
            metric: metric,
            points: scored?.points,
            notice: notice,
          ),
          const SizedBox(height: 14),
          _Stats(
            metric: metric,
            weather: weather,
            projected: scored?.projected,
          ),
          const SizedBox(height: 14),
          DayBars(
            metric: metric,
            daily: weather?.daily ?? const [],
            normal: weather?.normal,
            today: day,
          ),
          const SizedBox(height: 14),
          if (mine)
            _Actions(
              starting: city.starting,
              onStart: onStart,
              onBench: onBench,
            )
          else
            Container(
              height: 54,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Ink.card,
                borderRadius: _pill,
              ),
              child: Text(
                'On ${team.name}',
                style: nunito(16, 20, weight: 900, color: Ink.soft),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.city,
    required this.team,
    required this.mine,
    required this.metric,
    required this.points,
    required this.notice,
  });

  final RosterCity city;
  final Team team;
  final bool mine;
  final Metric metric;
  final double? points;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final bench = !city.starting;
    return Row(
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
                style: nunito(26, 28, weight: 900),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Container(
                    key: const ValueKey('slot-tag'),
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bench ? Ink.line : Ink.metric(metric),
                      borderRadius: const BorderRadius.all(Radius.circular(6)),
                    ),
                    child: Text(
                      city.slot.label.toUpperCase(),
                      style: nunito(
                        11,
                        14,
                        weight: 900,
                        tracking: 0.08,
                        color: bench ? Ink.text : Ink.bar,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      notice ??
                          '${bench ? 'Bench' : 'Starting'} · ${team.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: nunito(13, 16, weight: 700, color: Ink.soft),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatPoints(points),
              key: const ValueKey('city-points'),
              style: inter(
                40,
                42,
                weight: 900,
                tracking: -0.02,
                // Bench points do not count, and the opponent is a neutral.
                color: bench ? Ink.soft : (mine ? Ink.mint : Ink.text),
              ),
            ),
            const SizedBox(width: 5),
            Text('pts', style: nunito(13, 16, color: Ink.soft)),
          ],
        ),
      ],
    );
  }
}

String formatPoints(double? value) => points(value);

class _Stats extends StatelessWidget {
  const _Stats({
    required this.metric,
    required this.weather,
    required this.projected,
  });

  final Metric metric;
  final Reading? weather;
  final double? projected;

  @override
  Widget build(BuildContext context) {
    final actual = weather?.actual, normal = weather?.normal;
    final String compare, compareLabel;
    if (metric == Metric.temperature) {
      compareLabel = 'From normal';
      if (actual == null || normal == null) {
        compare = '—';
      } else {
        final by = actual - normal;
        compare = by.abs() < 0.05
            ? '0.0°F'
            : '${by < 0 ? '−' : '+'}${by.abs().toStringAsFixed(1)}°F';
      }
    } else {
      compareLabel = 'Of normal';
      // No ratio against a normal of zero.
      compare = actual == null || normal == null || normal <= 0
          ? '—'
          : '${(actual / normal).toStringAsFixed(1)}×';
    }
    Widget cell(String value, String caption) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, maxLines: 1, style: inter(16, 20)),
        const SizedBox(height: 2),
        Text(
          caption,
          maxLines: 1,
          style: nunito(12, 16, weight: 700, color: Ink.soft),
        ),
      ],
    );
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Ink.card,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          cell(amount(metric, actual), 'This week'),
          cell(amount(metric, normal), 'Normal'),
          cell(compare, compareLabel),
          cell(points(projected), 'Projected'),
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

class _Actions extends StatelessWidget {
  const _Actions({required this.starting, this.onStart, this.onBench});

  final bool starting;
  final VoidCallback? onStart, onBench;

  @override
  Widget build(BuildContext context) {
    Widget button(
      String text, {
      required bool primary,
      required bool current,
      required VoidCallback? action,
    }) => Semantics(
      button: true,
      selected: current,
      label: text,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? Ink.teal : Ink.card,
            borderRadius: _pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current) ...[
                GameIconView(
                  GameIcon.check,
                  color: primary ? Ink.bar : Ink.text,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                text,
                style: nunito(
                  16,
                  20,
                  weight: 900,
                  color: primary ? Ink.bar : Ink.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: button(
            'Bench',
            primary: false,
            current: !starting,
            action: onBench,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: button(
            'Start',
            primary: true,
            current: starting,
            action: onStart,
          ),
        ),
      ],
    );
  }
}
