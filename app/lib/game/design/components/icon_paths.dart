import 'package:flutter/widgets.dart';

import 'game_icon.dart';

/// The paths of the thermometer and of the icons that came after the
/// Paper boards: copy, info, again, close. Drawn in the boards' weight, on an 18 or a 16 point box.
Path lateIconPath(GameIcon icon) {
  final p = Path();
  switch (icon) {
    case GameIcon.copy:
      // Two sheets, the front one whole.
      p
        ..addRRect(
          RRect.fromLTRBR(6.5, 6.5, 16, 16, const Radius.circular(2.5)),
        )
        ..moveTo(3.5, 11.5)
        ..arcToPoint(const Offset(2, 10), radius: const Radius.circular(1.5))
        ..lineTo(2, 3.5)
        ..arcToPoint(const Offset(3.5, 2), radius: const Radius.circular(1.5))
        ..lineTo(10, 2)
        ..arcToPoint(
          const Offset(11.5, 3.5),
          radius: const Radius.circular(1.5),
        );
    case GameIcon.info:
      p
        ..addOval(Rect.fromCircle(center: const Offset(9, 9), radius: 7.5))
        ..moveTo(9, 8.5)
        ..relativeLineTo(0, 4.2)
        ..moveTo(9, 5.4)
        ..relativeLineTo(0, 0.1);
    case GameIcon.again:
      // Most of a circle, and the head of its arrow.
      p
        ..moveTo(15.2, 9)
        ..arcToPoint(
          const Offset(13.4, 4.6),
          radius: const Radius.circular(6.2),
          largeArc: true,
        )
        ..moveTo(13.8, 1.6)
        ..lineTo(13.8, 5)
        ..lineTo(10.4, 5);
    case GameIcon.close:
      p
        ..moveTo(3.5, 3.5)
        ..lineTo(12.5, 12.5)
        ..moveTo(12.5, 3.5)
        ..lineTo(3.5, 12.5);
    case GameIcon.minus:
      p
        ..moveTo(3, 8)
        ..relativeLineTo(10, 0);
    case GameIcon.thermometer:
      p
        ..addRRect(
          RRect.fromLTRBR(2.3, 0.8, 5.7, 10.5, const Radius.circular(1.7)),
        )
        ..addOval(Rect.fromCircle(center: const Offset(4, 10.2), radius: 3.2));
    default:
      break;
  }
  return p;
}
