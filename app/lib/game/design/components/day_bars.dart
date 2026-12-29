import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../model.dart';
import '../design.dart';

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
                    style: (i + 1 == today ? Txt.captionBlack : Txt.captionBold)
                        .tint(
                          i + 1 == today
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
