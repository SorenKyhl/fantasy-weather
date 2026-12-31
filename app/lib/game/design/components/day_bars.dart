import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../format.dart';
import '../../model.dart';
import '../design.dart';

/// Monday to Sunday. A solid bar is a reported day, a flat line a reported
/// zero, a dashed outline a day without a report. Temperature days show how
/// far the day's mean was from the week's normal. A finger that stays down
/// on a day shows its value above it, and follows from day to day.
class DayBars extends StatefulWidget {
  const DayBars({
    super.key,
    required this.metric,
    required this.daily,
    required this.normal,
    required this.today,
    this.held,
  });

  final Metric metric;
  final List<double?> daily;
  final double? normal;
  final int today;

  /// A day that shows its value from the start: for the gallery.
  final int? held;

  static const height = 62.0;

  @override
  State<DayBars> createState() => _DayBarsState();
}

class _DayBarsState extends State<DayBars> {
  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  late int? _held = widget.held;
  final _seen = <int>{};

  double? _day(int i) => i < widget.daily.length ? widget.daily[i] : null;

  /// "Tue 41.2°F" and "6.1°F warmer", or "No report".
  (String, String?) _says(int i) {
    final value = _day(i), normal = widget.normal;
    final day = weekdays[i];
    if (value == null) return ('$day  No report', null);
    final text = '$day  ${amount(widget.metric, value)}';
    if (widget.metric != Metric.temperature || normal == null) {
      return (text, null);
    }
    final off = value - normal;
    if (off.abs() < 0.05) return (text, 'at normal');
    return (
      text,
      '${off.abs().toStringAsFixed(1)}°F ${off > 0 ? 'warmer' : 'colder'}',
    );
  }

  void _hold(Offset? at, double width) {
    final next = at == null
        ? null
        : (at.dx / width * 7).floor().clamp(0, 6).toInt();
    if (next != null) _seen.add(next);
    if (next == _held) return;
    // The hold itself gave the first tick.
    if (next != null && _held != null) Haptics.play(Haptic.select);
    setState(() => _held = next);
  }

  @override
  Widget build(BuildContext context) {
    final metric = widget.metric, normal = widget.normal;
    final values = [
      for (var i = 0; i < 7; i++)
        switch (_day(i)) {
          null => null,
          final v when metric == Metric.temperature =>
            normal == null ? null : (v - normal).abs(),
          final v => v,
        },
    ];
    final most = values.whereType<double>().fold(0.0, math.max);
    final color = Ink.metric(metric);
    final held = _held, today = widget.today;
    final time = Motion.unless(
      MediaQuery.disableAnimationsOf(context),
      Motion.quick,
    );
    return LayoutBuilder(
      builder: (context, box) => Hold(
        id: 'city.day_bars',
        data: () {
          final days = _seen.length;
          _seen.clear();
          return {'metric': widget.metric.name, 'days_seen': days};
        },
        onHeld: (at) => _hold(at, box.maxWidth),
        child: SizedBox(
          height: DayBars.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Semantics(
                        label: [_says(i).$1, ?_says(i).$2].join(', '),
                        excludeSemantics: true,
                        child: AnimatedOpacity(
                          opacity: held == null || held == i ? 1 : Motion.aside,
                          duration: time,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              DayBar(values[i], most: most, color: color),
                              const SizedBox(height: 6),
                              Text(
                                _letters[i],
                                style:
                                    (i + 1 == today
                                            ? Txt.captionBlack
                                            : Txt.captionBold)
                                        .tint(
                                          i + 1 == today
                                              ? Ink.text
                                              : (values[i] == null
                                                    ? Ink.dim
                                                    : Ink.soft),
                                        ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (held != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: DayBars.height,
                  child: Align(
                    // Over its day, and never past an edge.
                    alignment: Alignment(held / 3 - 1, 0),
                    child: _DayValue(_says(held)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The value of the day under the finger.
class _DayValue extends StatelessWidget {
  const _DayValue(this.says);

  final (String, String?) says;

  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: const BoxDecoration(color: Ink.pop, borderRadius: Corners.r6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(says.$1, maxLines: 1, style: Txt.numLabel),
        if (says.$2 case final off?) ...[
          const SizedBox(width: 8),
          Text(off, maxLines: 1, style: Txt.captionBold.tint(Ink.soft)),
        ],
      ],
    ),
  );
}
