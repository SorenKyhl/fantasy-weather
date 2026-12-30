import 'package:flutter/widgets.dart';

import '../design.dart';

/// The shadow the rows sheet casts on the globe: up and out from its top
/// edge, round its corners, and none under the glass itself. A hairline on
/// the edge keeps the sheet's shape over a night globe, where a shadow does
/// not show.
class SheetShadow extends CustomPainter {
  const SheetShadow();

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = RRect.fromRectAndCorners(
      Rect.fromLTRB(
        0,
        Effects.sheetShadowReach,
        size.width,
        // Past the foot, so the stroke's lower edge is out of sight.
        size.height + Effects.sheetShadowReach,
      ),
      topLeft: Corners.sheet,
      topRight: Corners.sheet,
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
    for (final (sigma, lift, color) in Effects.sheetShadow) {
      canvas.drawRRect(
        sheet.shift(Offset(0, -lift)),
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas
      ..restore()
      // The hairline stops at the sheet's foot: nothing of it shows under
      // the tab bar.
      ..clipRect(Offset.zero & size)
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
