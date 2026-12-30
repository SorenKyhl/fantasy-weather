import 'package:flutter/widgets.dart';

import 'colors.dart';
import 'effects.dart';

/// Paints the two lines of a score bar, and on each the part of one city
/// while it glows. [now] is the split, each city's share of its line, and
/// how much the two parts show. [beat] is the strength of the glow.
class SharePainter extends CustomPainter {
  const SharePainter(this.now, {required this.none, required this.beat});

  final List<double> now;
  final bool none;
  final double beat;

  static const gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final left = (size.width - gap) * now[0];
    void line(double from, double to, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(from, 0, to, size.height, radius),
      Paint()..color = color,
    );
    line(0, left, none ? Ink.away : Ink.accent);
    line(left + gap, size.width, Ink.away);
    final shown = now[3];
    if (shown <= 0) return;
    void part(double from, double to, Color color) {
      if ((to - from).abs() < 0.5) return;
      final shape = RRect.fromLTRBR(from, 0, to, size.height, radius);
      canvas
        ..drawRRect(
          shape.inflate(1),
          Paint()
            ..color = color.withValues(alpha: shown * (0.35 + 0.5 * beat))
            ..maskFilter = Effects.glow(3 + 2 * beat),
        )
        ..drawRRect(
          shape,
          Paint()..color = color.withValues(alpha: shown * (0.8 + 0.2 * beat)),
        );
    }

    part(left - left * now[1], left, Ink.accentGlow);
    final right = size.width - left - gap;
    part(left + gap, left + gap + right * now[2], Ink.text);
  }

  @override
  bool shouldRepaint(SharePainter old) =>
      old.beat != beat || old.none != none || old.now != now;
}
