import 'package:flutter/widgets.dart';

/// The line icons of the Paper boards, redrawn from their SVG path data.
enum GameIcon {
  globe(24, 2),
  week(24, 2),
  cities(24, 2),
  league(24, 2),
  chevronDown(14, 2),
  back(20, 2.2),
  check(16, 2.4),
  forward(20, 2.2),
  plus(16, 2.2),
  upDown(14, 1.8, width: 10),
  drop(14, 0, width: 12),
  snowflake(14, 1.8),
  thermometer(14, 0, width: 8),
  crown(14, 0, width: 18);

  const GameIcon(this.box, this.stroke, {double? width}) : width = width ?? box;

  /// The icon's height, its line width and its own width.
  final double box, stroke, width;

  Path get path {
    final p = Path();
    switch (this) {
      case crown:
        p
          ..moveTo(1, 3)
          ..lineTo(5.4, 6.8)
          ..lineTo(9, 1)
          ..lineTo(12.6, 6.8)
          ..lineTo(17, 3)
          ..lineTo(15.4, 11)
          ..lineTo(2.6, 11)
          ..close()
          ..addRRect(
            RRect.fromLTRBR(2.6, 12.2, 15.4, 14, const Radius.circular(0.9)),
          );
      case globe:
        p
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9))
          ..moveTo(3, 12)
          ..relativeLineTo(18, 0)
          ..moveTo(12, 3)
          ..relativeCubicTo(2.8, 2.6, 4, 5.6, 4, 9)
          ..relativeCubicTo(0, 3.4, -1.2, 6.4, -4, 9)
          ..relativeCubicTo(-2.8, -2.6, -4, -5.6, -4, -9)
          ..relativeCubicTo(0, -3.4, 1.2, -6.4, 4, -9)
          ..close();
      case week:
        p
          ..moveTo(13, 3)
          ..lineTo(5, 13.5)
          ..relativeLineTo(6, 0)
          ..lineTo(10, 21)
          ..relativeLineTo(8, -10.5)
          ..relativeLineTo(-6, 0)
          ..close();
      case cities:
        p
          ..moveTo(4, 20)
          ..lineTo(4, 10)
          ..relativeLineTo(5, -3)
          ..relativeLineTo(0, 13)
          ..moveTo(9, 20)
          ..lineTo(9, 4)
          ..relativeLineTo(7, 0)
          ..relativeLineTo(0, 16)
          ..moveTo(16, 11)
          ..relativeLineTo(4, 0)
          ..relativeLineTo(0, 9)
          ..moveTo(3, 20)
          ..relativeLineTo(18, 0);
      case league:
        p
          ..moveTo(8, 4)
          ..relativeLineTo(8, 0)
          ..relativeLineTo(0, 5)
          ..arcToPoint(const Offset(8, 9), radius: const Radius.circular(4))
          ..close()
          ..moveTo(8, 6)
          ..lineTo(5, 6)
          ..relativeCubicTo(0, 2.5, 1, 4, 3, 4)
          ..moveTo(16, 6)
          ..relativeLineTo(3, 0)
          ..relativeCubicTo(0, 2.5, -1, 4, -3, 4)
          ..moveTo(12, 13)
          ..relativeLineTo(0, 4)
          ..moveTo(8.5, 20)
          ..relativeLineTo(7, 0)
          ..moveTo(10, 17)
          ..relativeLineTo(4, 0);
      case chevronDown:
        p
          ..moveTo(3.5, 5.5)
          ..lineTo(7, 9)
          ..relativeLineTo(3.5, -3.5);
      case back:
        p
          ..moveTo(12, 4.5)
          ..lineTo(6.5, 10)
          ..relativeLineTo(5.5, 5.5);
      case forward:
        p
          ..moveTo(8, 4.5)
          ..lineTo(13.5, 10)
          ..lineTo(8, 15.5);
      case upDown:
        p
          ..moveTo(1.5, 5)
          ..lineTo(5, 1.5)
          ..lineTo(8.5, 5)
          ..moveTo(1.5, 9)
          ..lineTo(5, 12.5)
          ..lineTo(8.5, 9);
      case plus:
        p
          ..moveTo(8, 3)
          ..relativeLineTo(0, 10)
          ..moveTo(3, 8)
          ..relativeLineTo(10, 0);
      case check:
        p
          ..moveTo(3, 8.5)
          ..lineTo(6.5, 12)
          ..lineTo(13, 4.5);
      case drop:
        p
          ..moveTo(6, 0.8)
          ..cubicTo(6, 0.8, 1, 6, 1, 9)
          ..arcToPoint(
            const Offset(11, 9),
            radius: const Radius.circular(5),
            clockwise: false,
          )
          ..cubicTo(11, 6, 6, 0.8, 6, 0.8)
          ..close();
      case snowflake:
        // Three crossed arms, in the weight of the other glyphs.
        for (final (dx, dy) in [(0.0, 5.6), (4.85, 2.8), (4.85, -2.8)]) {
          p
            ..moveTo(7 - dx, 7 - dy)
            ..lineTo(7 + dx, 7 + dy);
        }
      case thermometer:
        p
          ..addRRect(
            RRect.fromLTRBR(2.3, 0.8, 5.7, 10.5, const Radius.circular(1.7)),
          )
          ..addOval(
            Rect.fromCircle(center: const Offset(4, 10.2), radius: 3.2),
          );
    }
    return p;
  }
}

/// One of the line icons, in a colour role.
class GameIconView extends StatelessWidget {
  const GameIconView(this.icon, {super.key, required this.color});

  final GameIcon icon;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(icon.width, icon.box),
    painter: _IconPainter(icon, color),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);

  final GameIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    if (icon.stroke > 0) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = icon.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
    }
    canvas.drawPath(icon.path, paint);
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}
