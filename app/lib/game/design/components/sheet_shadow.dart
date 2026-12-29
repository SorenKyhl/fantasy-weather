import 'package:flutter/widgets.dart';

import '../design.dart';

/// The shadow the rows sheet casts on the globe: up and out from its top
/// edge, round its corners, and none under the glass itself. A hairline on
/// the edge keeps the sheet's shape over a night globe, where a shadow does
/// not show.
class SheetShadow extends CustomPainter {
  const SheetShadow();

  /// How far above the sheet the shadow is painted.
  static const reach = 56.0;

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = RRect.fromRectAndCorners(
      Rect.fromLTRB(0, reach, size.width, size.height + 24),
      topLeft: const Radius.circular(24),
      topRight: const Radius.circular(24),
    );
    final outline = Path()..addRRect(sheet);
    canvas
      ..save()
      // Only outside the sheet: the glass stays as clear as it was.
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          outline,
        ),
      );
    for (final (sigma, lift, alpha) in const [
      (24.0, 10.0, 0xa6),
      (7.0, 2.0, 0x73),
    ]) {
      canvas.drawRRect(
        sheet.shift(Offset(0, -lift)),
        Paint()
          ..color = Color.fromARGB(alpha, 0, 0, 0)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas
      ..restore()
      ..drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Ink.edge,
      );
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(SheetShadow old) => false;
}
