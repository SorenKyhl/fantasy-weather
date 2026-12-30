import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design.dart';

/// One day of [DayBars]: a solid bar for a reported day, as tall as its
/// share of [most]; a flat line for a reported zero; a dashed outline for
/// a day without a report ([value] null).
class DayBar extends StatelessWidget {
  const DayBar(
    this.value, {
    super.key,
    required this.most,
    required this.color,
  });

  final double? value;
  final double most;
  final Color color;

  static const _tallest = 40.0;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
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
